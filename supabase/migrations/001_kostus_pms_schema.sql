-- ============================================================================
-- KostUs PMS — 100% Production Database Schema, Atomic RPCs, Storage & RLS
-- ============================================================================
-- Fitur Keamanan & Integritas Produksi:
-- 1. Autentikasi nyata via Supabase Auth + profil peran otomatis (owner / tenant).
-- 2. Pemilik Kost (owner) memegang AKSES PENUH atas properti, kamar, keuangan,
--    penghuni, dan pengaturan kost miliknya.
-- 3. Penghuni Kost (tenant) hanya dapat mengakses kamar, pengumuman, keluhan,
--    dan tagihan miliknya sendiri.
-- 4. Transaksi atomik (Check-in, Check-out, Klaim Kode Akses, Tagihan Massal,
--    Verifikasi Pembayaran & DP, dan Kalkulasi Denda Jatuh Tempo).
-- 5. Bucket Storage terpisah: Publik (logo, foto kamar, QRIS) & Privat (KTP,
--    bukti transfer, foto keluhan, nota pengeluaran).
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ----------------------------------------------------------------------------
-- 0. HELPER UMUM (UPDATED_AT & SAFE UUID PARSER UNTUK STORAGE RLS)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.try_parse_uuid(p_text TEXT)
RETURNS UUID
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    RETURN p_text::UUID;
EXCEPTION WHEN OTHERS THEN
    RETURN NULL;
END;
$$;

-- ----------------------------------------------------------------------------
-- 1. PROFIL PENGGUNA (TERHUBUNG OTOMATIS DENGAN SUPABASE AUTH)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'tenant' CHECK (role IN ('owner', 'tenant')),
    full_name TEXT NOT NULL DEFAULT '',
    phone TEXT NOT NULL DEFAULT '',
    avatar_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_user_profiles_updated_at
    BEFORE UPDATE ON public.user_profiles
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_role TEXT;
BEGIN
    v_role := COALESCE(NEW.raw_user_meta_data->>'role', 'tenant');
    IF v_role NOT IN ('owner', 'tenant') THEN
        v_role := 'tenant';
    END IF;

    INSERT INTO public.user_profiles (id, role, full_name, phone)
    VALUES (
        NEW.id,
        v_role,
        COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
        COALESCE(NEW.raw_user_meta_data->>'phone', '')
    )
    ON CONFLICT (id) DO NOTHING;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- ----------------------------------------------------------------------------
-- 2. PROFIL KOST & PENGATURAN PENUH PEMILIK
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.kost_profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    address TEXT NOT NULL DEFAULT '',
    owner_name TEXT NOT NULL DEFAULT '',
    whatsapp_number TEXT NOT NULL DEFAULT '',
    logo_url TEXT,
    bank_name TEXT NOT NULL DEFAULT '',
    bank_account_number TEXT NOT NULL DEFAULT '',
    bank_account_holder TEXT NOT NULL DEFAULT '',
    qris_image_url TEXT,
    rules_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    late_fee_per_day INTEGER NOT NULL DEFAULT 0 CHECK (late_fee_per_day >= 0),
    default_electricity_fee INTEGER NOT NULL DEFAULT 0 CHECK (default_electricity_fee >= 0),
    default_water_fee INTEGER NOT NULL DEFAULT 0 CHECK (default_water_fee >= 0),
    default_wifi_fee INTEGER NOT NULL DEFAULT 0 CHECK (default_wifi_fee >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_kost_profiles_updated_at
    BEFORE UPDATE ON public.kost_profiles
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 3. MANAJEMEN KAMAR & FASILITAS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.rooms (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kost_id UUID NOT NULL REFERENCES public.kost_profiles(id) ON DELETE CASCADE,
    room_number TEXT NOT NULL,
    floor TEXT NOT NULL DEFAULT 'Lantai 1',
    type_name TEXT NOT NULL DEFAULT 'Standar',
    size_sqm NUMERIC(5,2) NOT NULL DEFAULT 9.0,
    facilities_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    price_monthly INTEGER NOT NULL DEFAULT 0 CHECK (price_monthly >= 0),
    price_6months INTEGER NOT NULL DEFAULT 0 CHECK (price_6months >= 0),
    price_yearly INTEGER NOT NULL DEFAULT 0 CHECK (price_yearly >= 0),
    allow_two_people BOOLEAN NOT NULL DEFAULT false,
    extra_person_fee INTEGER NOT NULL DEFAULT 0 CHECK (extra_person_fee >= 0),
    status TEXT NOT NULL DEFAULT 'available' CHECK (status IN ('available', 'occupied', 'maintenance')),
    photo_urls_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (kost_id, room_number)
);

CREATE TRIGGER trg_rooms_updated_at
    BEFORE UPDATE ON public.rooms
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 4. DATA PENGHUNI KOST & KODE AKSES UNIK
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.tenants (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kost_id UUID NOT NULL REFERENCES public.kost_profiles(id) ON DELETE CASCADE,
    room_id UUID REFERENCES public.rooms(id) ON DELETE SET NULL,
    auth_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    full_name TEXT NOT NULL,
    phone TEXT NOT NULL,
    ktp_photo_path TEXT,
    emergency_contact_name TEXT NOT NULL DEFAULT '',
    emergency_contact_phone TEXT NOT NULL DEFAULT '',
    invite_code TEXT NOT NULL UNIQUE,
    check_in_date DATE NOT NULL DEFAULT CURRENT_DATE,
    check_out_date DATE,
    billing_day_of_month INTEGER NOT NULL DEFAULT 1 CHECK (billing_day_of_month BETWEEN 1 AND 28),
    duration_type TEXT NOT NULL DEFAULT 'monthly' CHECK (duration_type IN ('monthly', 'semester', 'yearly')),
    occupants_count INTEGER NOT NULL DEFAULT 1 CHECK (occupants_count BETWEEN 1 AND 2),
    deposit_amount INTEGER NOT NULL DEFAULT 0 CHECK (deposit_amount >= 0),
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_tenants_updated_at
    BEFORE UPDATE ON public.tenants
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 5. TAGIHAN, BUKTI TRANSFER & PEMBAYARAN (MENDUKUNG LUNAS & DP/CICILAN)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.invoices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kost_id UUID NOT NULL REFERENCES public.kost_profiles(id) ON DELETE CASCADE,
    tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
    room_id UUID REFERENCES public.rooms(id) ON DELETE SET NULL,
    invoice_number TEXT NOT NULL UNIQUE,
    period_label TEXT NOT NULL,
    billing_year INTEGER NOT NULL DEFAULT EXTRACT(YEAR FROM CURRENT_DATE)::INT,
    billing_month INTEGER NOT NULL DEFAULT EXTRACT(MONTH FROM CURRENT_DATE)::INT CHECK (billing_month BETWEEN 1 AND 12),
    rent_amount INTEGER NOT NULL DEFAULT 0 CHECK (rent_amount >= 0),
    electricity_fee INTEGER NOT NULL DEFAULT 0 CHECK (electricity_fee >= 0),
    water_fee INTEGER NOT NULL DEFAULT 0 CHECK (water_fee >= 0),
    wifi_fee INTEGER NOT NULL DEFAULT 0 CHECK (wifi_fee >= 0),
    other_fee INTEGER NOT NULL DEFAULT 0 CHECK (other_fee >= 0),
    late_fee INTEGER NOT NULL DEFAULT 0 CHECK (late_fee >= 0),
    total_amount INTEGER GENERATED ALWAYS AS (
        rent_amount + electricity_fee + water_fee + wifi_fee + other_fee + late_fee
    ) STORED,
    paid_amount INTEGER NOT NULL DEFAULT 0 CHECK (paid_amount >= 0),
    due_date DATE NOT NULL,
    status TEXT NOT NULL DEFAULT 'unpaid' CHECK (status IN ('unpaid', 'pending_verification', 'partial', 'paid', 'overdue')),
    payment_method TEXT DEFAULT 'transfer' CHECK (payment_method IN ('transfer', 'qris', 'cash')),
    payment_proof_path TEXT,
    rejection_note TEXT,
    paid_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_invoices_updated_at
    BEFORE UPDATE ON public.invoices
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 6. PEMBUKUAN PENGELUARAN OPERASIONAL PEMILIK
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.expenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kost_id UUID NOT NULL REFERENCES public.kost_profiles(id) ON DELETE CASCADE,
    category TEXT NOT NULL DEFAULT 'other' CHECK (category IN ('electricity', 'water', 'wifi', 'maintenance', 'cleaning', 'tax', 'other')),
    title TEXT NOT NULL,
    amount INTEGER NOT NULL CHECK (amount > 0),
    expense_date DATE NOT NULL DEFAULT CURRENT_DATE,
    receipt_path TEXT,
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 7. TIKET KELUHAN & PERBAIKAN KAMAR
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.maintenance_tickets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kost_id UUID NOT NULL REFERENCES public.kost_profiles(id) ON DELETE CASCADE,
    tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
    room_id UUID REFERENCES public.rooms(id) ON DELETE SET NULL,
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    photo_path TEXT,
    priority TEXT NOT NULL DEFAULT 'medium' CHECK (priority IN ('low', 'medium', 'high')),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'in_progress', 'resolved')),
    owner_note TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_maintenance_tickets_updated_at
    BEFORE UPDATE ON public.maintenance_tickets
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 8. PENGUMUMAN KOST
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.announcements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    kost_id UUID NOT NULL REFERENCES public.kost_profiles(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    is_pinned BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- INDEX PERFORMA
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_kost_profiles_owner ON public.kost_profiles(owner_user_id);
CREATE INDEX IF NOT EXISTS idx_rooms_kost_status ON public.rooms(kost_id, status);
CREATE INDEX IF NOT EXISTS idx_tenants_kost_active ON public.tenants(kost_id, is_active);
CREATE INDEX IF NOT EXISTS idx_tenants_auth_user ON public.tenants(auth_user_id);
CREATE INDEX IF NOT EXISTS idx_invoices_kost_status ON public.invoices(kost_id, status);
CREATE INDEX IF NOT EXISTS idx_invoices_tenant_period ON public.invoices(tenant_id, billing_year, billing_month);
CREATE INDEX IF NOT EXISTS idx_expenses_kost_date ON public.expenses(kost_id, expense_date);
CREATE INDEX IF NOT EXISTS idx_tickets_kost_status ON public.maintenance_tickets(kost_id, status);

-- ----------------------------------------------------------------------------
-- HELPER KEAMANAN RLS
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_kost_owner(p_kost_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.kost_profiles
        WHERE id = p_kost_id AND owner_user_id = auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.is_active_tenant_of_kost(p_kost_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.tenants
        WHERE kost_id = p_kost_id
          AND auth_user_id = auth.uid()
          AND is_active = true
    );
$$;

-- ----------------------------------------------------------------------------
-- FUNGSI RPC ATOMIK PRODUKSI
-- ----------------------------------------------------------------------------

-- A) Check-in Penghuni Baru secara Atomik (Kunci Kamar -> Buat Penghuni -> Set Occupied)
CREATE OR REPLACE FUNCTION public.check_in_tenant(
    p_kost_id UUID,
    p_room_id UUID,
    p_full_name TEXT,
    p_phone TEXT,
    p_emergency_name TEXT DEFAULT '',
    p_emergency_phone TEXT DEFAULT '',
    p_check_in_date DATE DEFAULT CURRENT_DATE,
    p_billing_day INTEGER DEFAULT 1,
    p_duration_type TEXT DEFAULT 'monthly',
    p_occupants_count INTEGER DEFAULT 1,
    p_deposit_amount INTEGER DEFAULT 0,
    p_ktp_photo_path TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
    v_room public.rooms%ROWTYPE;
    v_code TEXT;
    v_tenant_id UUID;
BEGIN
    IF NOT public.is_kost_owner(p_kost_id) THEN
        RAISE EXCEPTION 'Akses ditolak: Anda bukan pemilik kost ini.';
    END IF;

    SELECT * INTO v_room
    FROM public.rooms
    WHERE id = p_room_id AND kost_id = p_kost_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kamar tidak ditemukan.';
    END IF;

    IF v_room.status <> 'available' THEN
        RAISE EXCEPTION 'Kamar % sedang tidak tersedia (status: %).', v_room.room_number, v_room.status;
    END IF;

    IF p_occupants_count = 2 AND NOT v_room.allow_two_people THEN
        RAISE EXCEPTION 'Kamar % tidak mengizinkan 2 penghuni.', v_room.room_number;
    END IF;

    -- Generate kode akses unik format KST-XXXX (anti tabrakan)
    LOOP
        v_code := 'KST-' || UPPER(SUBSTRING(REPLACE(gen_random_uuid()::TEXT, '-', '') FROM 1 FOR 6));
        EXIT WHEN NOT EXISTS (SELECT 1 FROM public.tenants WHERE invite_code = v_code);
    END LOOP;

    INSERT INTO public.tenants (
        kost_id, room_id, full_name, phone, ktp_photo_path,
        emergency_contact_name, emergency_contact_phone, invite_code,
        check_in_date, billing_day_of_month, duration_type,
        occupants_count, deposit_amount, is_active
    ) VALUES (
        p_kost_id, p_room_id, TRIM(p_full_name), TRIM(p_phone), p_ktp_photo_path,
        COALESCE(TRIM(p_emergency_name), ''), COALESCE(TRIM(p_emergency_phone), ''), v_code,
        COALESCE(p_check_in_date, CURRENT_DATE), LEAST(GREATEST(p_billing_day, 1), 28),
        p_duration_type, p_occupants_count, GREATEST(p_deposit_amount, 0), true
    )
    RETURNING id INTO v_tenant_id;

    UPDATE public.rooms
    SET status = 'occupied', updated_at = now()
    WHERE id = p_room_id;

    RETURN jsonb_build_object(
        'tenant_id', v_tenant_id,
        'invite_code', v_code,
        'room_number', v_room.room_number
    );
END;
$$;

-- B) Check-out Penghuni secara Atomik (Nonaktifkan Penghuni -> Kosongkan Kamar, Riwayat Tetap Aman)
CREATE OR REPLACE FUNCTION public.check_out_tenant(p_tenant_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tenant public.tenants%ROWTYPE;
BEGIN
    SELECT * INTO v_tenant
    FROM public.tenants
    WHERE id = p_tenant_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Data penghuni tidak ditemukan.';
    END IF;

    IF NOT public.is_kost_owner(v_tenant.kost_id) THEN
        RAISE EXCEPTION 'Akses ditolak: Anda bukan pemilik kost ini.';
    END IF;

    UPDATE public.tenants
    SET is_active = false, check_out_date = CURRENT_DATE, updated_at = now()
    WHERE id = p_tenant_id;

    IF v_tenant.room_id IS NOT NULL THEN
        UPDATE public.rooms
        SET status = 'available', updated_at = now()
        WHERE id = v_tenant.room_id;
    END IF;
END;
$$;

-- C) Klaim Kode Akses oleh Akun Penghuni Saat Login / Onboarding
CREATE OR REPLACE FUNCTION public.claim_tenant_invite_code(p_invite_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tenant public.tenants%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Pengguna harus login terlebih dahulu.';
    END IF;

    SELECT * INTO v_tenant
    FROM public.tenants
    WHERE UPPER(invite_code) = UPPER(TRIM(p_invite_code))
      AND is_active = true
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kode akses tidak ditemukan atau masa sewa sudah berakhir.';
    END IF;

    IF v_tenant.auth_user_id IS NOT NULL AND v_tenant.auth_user_id <> auth.uid() THEN
        RAISE EXCEPTION 'Kode akses ini sudah terhubung dengan akun penghuni lain.';
    END IF;

    UPDATE public.tenants
    SET auth_user_id = auth.uid(), updated_at = now()
    WHERE id = v_tenant.id;

    UPDATE public.user_profiles
    SET role = 'tenant',
        full_name = CASE WHEN full_name = '' THEN v_tenant.full_name ELSE full_name END,
        phone = CASE WHEN phone = '' THEN v_tenant.phone ELSE phone END,
        updated_at = now()
    WHERE id = auth.uid();

    RETURN jsonb_build_object(
        'tenant_id', v_tenant.id,
        'kost_id', v_tenant.kost_id,
        'room_id', v_tenant.room_id,
        'full_name', v_tenant.full_name
    );
END;
$$;

-- D) Generate Tagihan Bulanan Massal untuk Semua Penghuni Aktif (1 Klik)
CREATE OR REPLACE FUNCTION public.generate_monthly_invoices(
    p_kost_id UUID,
    p_billing_year INTEGER,
    p_billing_month INTEGER,
    p_period_label TEXT,
    p_electricity_fee INTEGER DEFAULT 0,
    p_water_fee INTEGER DEFAULT 0,
    p_wifi_fee INTEGER DEFAULT 0
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
    v_rec RECORD;
    v_rent INTEGER;
    v_due DATE;
    v_inv_no TEXT;
    v_created INTEGER := 0;
BEGIN
    IF NOT public.is_kost_owner(p_kost_id) THEN
        RAISE EXCEPTION 'Akses ditolak: Anda bukan pemilik kost ini.';
    END IF;

    FOR v_rec IN
        SELECT t.*, r.price_monthly, r.price_6months, r.price_yearly, r.extra_person_fee, r.room_number
        FROM public.tenants t
        JOIN public.rooms r ON r.id = t.room_id
        WHERE t.kost_id = p_kost_id
          AND t.is_active = true
          AND NOT EXISTS (
              SELECT 1 FROM public.invoices i
              WHERE i.tenant_id = t.id
                AND i.billing_year = p_billing_year
                AND i.billing_month = p_billing_month
          )
    LOOP
        v_rent := CASE v_rec.duration_type
            WHEN 'semester' THEN CASE WHEN v_rec.price_6months > 0 THEN v_rec.price_6months ELSE v_rec.price_monthly * 6 END
            WHEN 'yearly' THEN CASE WHEN v_rec.price_yearly > 0 THEN v_rec.price_yearly ELSE v_rec.price_monthly * 12 END
            ELSE v_rec.price_monthly
        END;

        IF v_rec.occupants_count = 2 THEN
            v_rent := v_rent + COALESCE(v_rec.extra_person_fee, 0);
        END IF;

        v_due := MAKE_DATE(p_billing_year, p_billing_month, LEAST(GREATEST(v_rec.billing_day_of_month, 1), 28));
        v_inv_no := 'INV-' || p_billing_year || LPAD(p_billing_month::TEXT, 2, '0') || '-' ||
                    REGEXP_REPLACE(UPPER(v_rec.room_number), '[^A-Z0-9]', '', 'g') || '-' ||
                    UPPER(SUBSTRING(REPLACE(gen_random_uuid()::TEXT, '-', '') FROM 1 FOR 4));

        INSERT INTO public.invoices (
            kost_id, tenant_id, room_id, invoice_number, period_label,
            billing_year, billing_month, rent_amount,
            electricity_fee, water_fee, wifi_fee, due_date, status
        ) VALUES (
            p_kost_id, v_rec.id, v_rec.room_id, v_inv_no, p_period_label,
            p_billing_year, p_billing_month, v_rent,
            GREATEST(p_electricity_fee, 0), GREATEST(p_water_fee, 0), GREATEST(p_wifi_fee, 0),
            v_due,
            CASE WHEN v_due < CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END
        );

        v_created := v_created + 1;
    END LOOP;

    RETURN v_created;
END;
$$;

-- E) Perbarui Status Menunggak & Hitung Denda Otomatis Berdasarkan Pengaturan Pemilik
CREATE OR REPLACE FUNCTION public.refresh_overdue_invoices(p_kost_id UUID)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_late_fee_per_day INTEGER;
    v_updated INTEGER;
BEGIN
    IF NOT public.is_kost_owner(p_kost_id) AND NOT public.is_active_tenant_of_kost(p_kost_id) THEN
        RAISE EXCEPTION 'Akses ditolak.';
    END IF;

    SELECT late_fee_per_day INTO v_late_fee_per_day
    FROM public.kost_profiles
    WHERE id = p_kost_id;

    UPDATE public.invoices
    SET status = 'overdue',
        late_fee = CASE
            WHEN COALESCE(v_late_fee_per_day, 0) > 0
            THEN GREATEST((CURRENT_DATE - due_date), 0) * v_late_fee_per_day
            ELSE late_fee
        END,
        updated_at = now()
    WHERE kost_id = p_kost_id
      AND status IN ('unpaid', 'overdue')
      AND due_date < CURRENT_DATE;

    GET DIAGNOSTICS v_updated = ROW_COUNT;
    RETURN v_updated;
END;
$$;

-- F) Verifikasi Pembayaran oleh Pemilik (Mendukung Lunas Penuh, DP/Partial, atau Tolak)
CREATE OR REPLACE FUNCTION public.verify_invoice_payment(
    p_invoice_id UUID,
    p_approve BOOLEAN,
    p_paid_amount INTEGER DEFAULT NULL,
    p_payment_method TEXT DEFAULT 'transfer',
    p_rejection_note TEXT DEFAULT NULL
)
RETURNS public.invoices
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_inv public.invoices%ROWTYPE;
    v_new_paid INTEGER;
    v_new_status TEXT;
BEGIN
    SELECT * INTO v_inv
    FROM public.invoices
    WHERE id = p_invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Tagihan tidak ditemukan.';
    END IF;

    IF NOT public.is_kost_owner(v_inv.kost_id) THEN
        RAISE EXCEPTION 'Akses ditolak: Hanya pemilik kost yang dapat memverifikasi pembayaran.';
    END IF;

    IF p_approve THEN
        v_new_paid := COALESCE(p_paid_amount, v_inv.total_amount);
        IF v_new_paid >= v_inv.total_amount THEN
            v_new_paid := v_inv.total_amount;
            v_new_status := 'paid';
        ELSE
            v_new_status := 'partial';
        END IF;

        UPDATE public.invoices
        SET paid_amount = v_new_paid,
            status = v_new_status,
            payment_method = COALESCE(p_payment_method, v_inv.payment_method),
            rejection_note = NULL,
            paid_at = CASE WHEN v_new_status = 'paid' THEN now() ELSE v_inv.paid_at END,
            updated_at = now()
        WHERE id = p_invoice_id
        RETURNING * INTO v_inv;
    ELSE
        UPDATE public.invoices
        SET status = CASE WHEN due_date < CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END,
            rejection_note = COALESCE(TRIM(p_rejection_note), 'Bukti pembayaran tidak valid, silakan unggah ulang.'),
            updated_at = now()
        WHERE id = p_invoice_id
        RETURNING * INTO v_inv;
    END IF;

    RETURN v_inv;
END;
$$;

-- ----------------------------------------------------------------------------
-- ROW LEVEL SECURITY (RLS) — ISOLASI DATA KETAT
-- ----------------------------------------------------------------------------
ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kost_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.maintenance_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;

-- 1) user_profiles
CREATE POLICY "User read own profile" ON public.user_profiles
    FOR SELECT USING (id = auth.uid());
CREATE POLICY "User update own profile" ON public.user_profiles
    FOR UPDATE USING (id = auth.uid()) WITH CHECK (id = auth.uid());

-- 2) kost_profiles
CREATE POLICY "Owner full access on kost_profiles" ON public.kost_profiles
    FOR ALL USING (owner_user_id = auth.uid()) WITH CHECK (owner_user_id = auth.uid());
CREATE POLICY "Tenant read own kost_profile" ON public.kost_profiles
    FOR SELECT USING (public.is_active_tenant_of_kost(id));

-- 3) rooms
CREATE POLICY "Owner full access on rooms" ON public.rooms
    FOR ALL USING (public.is_kost_owner(kost_id)) WITH CHECK (public.is_kost_owner(kost_id));
CREATE POLICY "Tenant read own room" ON public.rooms
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM public.tenants
            WHERE tenants.room_id = rooms.id
              AND tenants.auth_user_id = auth.uid()
              AND tenants.is_active = true
        )
    );

-- 4) tenants
CREATE POLICY "Owner full access on tenants" ON public.tenants
    FOR ALL USING (public.is_kost_owner(kost_id)) WITH CHECK (public.is_kost_owner(kost_id));
CREATE POLICY "Tenant read self" ON public.tenants
    FOR SELECT USING (auth_user_id = auth.uid());

-- 5) invoices
CREATE POLICY "Owner full access on invoices" ON public.invoices
    FOR ALL USING (public.is_kost_owner(kost_id)) WITH CHECK (public.is_kost_owner(kost_id));
CREATE POLICY "Tenant read own invoices" ON public.invoices
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM public.tenants
            WHERE tenants.id = invoices.tenant_id AND tenants.auth_user_id = auth.uid()
        )
    );
CREATE POLICY "Tenant submit payment proof" ON public.invoices
    FOR UPDATE USING (
        EXISTS (
            SELECT 1 FROM public.tenants
            WHERE tenants.id = invoices.tenant_id AND tenants.auth_user_id = auth.uid()
        )
        AND status IN ('unpaid', 'overdue', 'partial', 'pending_verification')
    )
    WITH CHECK (status = 'pending_verification');

-- 6) expenses (khusus pemilik)
CREATE POLICY "Owner full access on expenses" ON public.expenses
    FOR ALL USING (public.is_kost_owner(kost_id)) WITH CHECK (public.is_kost_owner(kost_id));

-- 7) maintenance_tickets
CREATE POLICY "Owner full access on tickets" ON public.maintenance_tickets
    FOR ALL USING (public.is_kost_owner(kost_id)) WITH CHECK (public.is_kost_owner(kost_id));
CREATE POLICY "Tenant read own tickets" ON public.maintenance_tickets
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM public.tenants
            WHERE tenants.id = maintenance_tickets.tenant_id AND tenants.auth_user_id = auth.uid()
        )
    );
CREATE POLICY "Tenant create own tickets" ON public.maintenance_tickets
    FOR INSERT WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.tenants
            WHERE tenants.id = maintenance_tickets.tenant_id
              AND tenants.auth_user_id = auth.uid()
              AND tenants.is_active = true
        )
    );

-- 8) announcements
CREATE POLICY "Owner full access on announcements" ON public.announcements
    FOR ALL USING (public.is_kost_owner(kost_id)) WITH CHECK (public.is_kost_owner(kost_id));
CREATE POLICY "Tenant read own kost announcements" ON public.announcements
    FOR SELECT USING (public.is_active_tenant_of_kost(kost_id));

-- ----------------------------------------------------------------------------
-- SUPABASE STORAGE BUCKETS & KEAMANAN FILE
-- Konvensi path file: "{kost_id}/{folder}/{filename}"
-- ----------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
    ('kost-public-media', 'kost-public-media', true, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp']),
    ('kost-private-docs', 'kost-private-docs', false, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
ON CONFLICT (id) DO NOTHING;

-- Bucket Publik (Logo Kost, Foto Kamar, QRIS Pemilik)
CREATE POLICY "Public read kost-public-media" ON storage.objects
    FOR SELECT USING (bucket_id = 'kost-public-media');

CREATE POLICY "Owner manage kost-public-media" ON storage.objects
    FOR ALL USING (
        bucket_id = 'kost-public-media'
        AND public.is_kost_owner(public.try_parse_uuid((storage.foldername(name))[1]))
    )
    WITH CHECK (
        bucket_id = 'kost-public-media'
        AND public.is_kost_owner(public.try_parse_uuid((storage.foldername(name))[1]))
    );

-- Bucket Privat (Foto KTP, Bukti Transfer, Foto Kerusakan, Nota Pengeluaran)
CREATE POLICY "Owner full access kost-private-docs" ON storage.objects
    FOR ALL USING (
        bucket_id = 'kost-private-docs'
        AND public.is_kost_owner(public.try_parse_uuid((storage.foldername(name))[1]))
    )
    WITH CHECK (
        bucket_id = 'kost-private-docs'
        AND public.is_kost_owner(public.try_parse_uuid((storage.foldername(name))[1]))
    );

CREATE POLICY "Tenant upload & view own docs in kost-private-docs" ON storage.objects
    FOR SELECT USING (
        bucket_id = 'kost-private-docs'
        AND public.is_active_tenant_of_kost(public.try_parse_uuid((storage.foldername(name))[1]))
        AND (storage.foldername(name))[2] IN ('payments', 'tickets')
        AND (storage.foldername(name))[3] = auth.uid()::TEXT
    );

CREATE POLICY "Tenant insert own docs in kost-private-docs" ON storage.objects
    FOR INSERT WITH CHECK (
        bucket_id = 'kost-private-docs'
        AND public.is_active_tenant_of_kost(public.try_parse_uuid((storage.foldername(name))[1]))
        AND (storage.foldername(name))[2] IN ('payments', 'tickets')
        AND (storage.foldername(name))[3] = auth.uid()::TEXT
    );

-- ----------------------------------------------------------------------------
-- AKTIFKAN SUPABASE REALTIME UNTUK SINKRONISASI SEKETIKA ANTAR HP
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    BEGIN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.rooms;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.invoices;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.maintenance_tickets;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.announcements;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
END $$;

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
NOTIFY pgrst, 'reload schema';