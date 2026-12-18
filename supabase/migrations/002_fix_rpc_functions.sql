-- ============================================================================
-- KostUs PMS — 002: Perbaikan & Pembaruan Seluruh Fungsi RPC Atomik (Idempoten)
-- ============================================================================
-- File ini HANYA berisi CREATE OR REPLACE FUNCTION, GRANT EXECUTE, dan reload
-- skema PostgREST (TANPA CREATE TABLE / CREATE POLICY / CREATE TRIGGER),
-- sehingga 100% aman ditempel & dijalankan berulang kali di Supabase SQL Editor.
--
-- Perbaikan utama:
-- 1. Mengganti `gen_random_bytes(...)` (ekstensi pgcrypto di schema `extensions`
--    yang tersembunyi akibat `SET search_path = public` sehingga memicu error
--    PostgreSQL 42883) dengan `gen_random_uuid()` bawaan inti PostgreSQL.
-- 2. Menyertakan `SET search_path = public, extensions` pada seluruh fungsi.
-- 3. Memberikan izin `GRANT EXECUTE` ke peran `authenticated` dan memaksa
--    PostgREST memuat ulang cache fungsi (`NOTIFY pgrst, 'reload schema'`).
-- ============================================================================

-- Helper keamanan milik kost & penghuni aktif (CREATE OR REPLACE — aman diulang)
CREATE OR REPLACE FUNCTION public.is_kost_owner(p_kost_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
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
SET search_path = public, extensions
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.tenants
        WHERE kost_id = p_kost_id
          AND auth_user_id = auth.uid()
          AND is_active = true
    );
$$;

-- 1) Check-in Penghuni Baru secara Atomik (Kunci Kamar -> Buat Penghuni -> Set Occupied)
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

    -- Generate kode akses unik format KST-XXXXXX menggunakan gen_random_uuid() bawaan PostgreSQL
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

-- 2) Check-out Penghuni secara Atomik (Nonaktifkan Penghuni -> Kosongkan Kamar)
CREATE OR REPLACE FUNCTION public.check_out_tenant(p_tenant_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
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

-- 3) Klaim Kode Akses oleh Akun Penghuni Saat Login / Onboarding
CREATE OR REPLACE FUNCTION public.claim_tenant_invite_code(p_invite_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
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

-- 4) Generate Tagihan Bulanan Massal untuk Semua Penghuni Aktif (1 Klik)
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

-- 5) Perbarui Status Menunggak & Hitung Denda Otomatis Berdasarkan Pengaturan Pemilik
CREATE OR REPLACE FUNCTION public.refresh_overdue_invoices(p_kost_id UUID)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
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

-- 6) Verifikasi Pembayaran oleh Pemilik (Mendukung Lunas Penuh, DP/Partial, atau Tolak)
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
SET search_path = public, extensions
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

-- Izin schema, tabel, sequence, & eksekusi RPC untuk pengguna terautentikasi + reload cache PostgREST
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
NOTIFY pgrst, 'reload schema';
