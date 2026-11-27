import 'package:flutter/material.dart';

/// Preset fasilitas & tipe kamar standar KostUs serta pemetaan ikonnya.
abstract final class RoomPresets {
  static const List<String> facilities = [
    'AC',
    'KM Dalam',
    'Kasur',
    'Lemari',
    'Meja Belajar',
    'WiFi',
    'Token Listrik',
    'Water Heater',
    'Parkir Beratap',
  ];

  static const List<String> roomTypes = [
    'Standar',
    'Deluxe',
    'VIP',
    'Eksekutif',
  ];

  static IconData iconForFacility(String facility) {
    final lower = facility.toLowerCase();
    if (lower.contains('ac')) return Icons.ac_unit_rounded;
    if (lower.contains('km') || lower.contains('mandi')) {
      return Icons.bathtub_outlined;
    }
    if (lower.contains('kasur') || lower.contains('bed')) {
      return Icons.bed_outlined;
    }
    if (lower.contains('lemari')) return Icons.door_sliding_outlined;
    if (lower.contains('meja')) return Icons.desk_outlined;
    if (lower.contains('wifi') || lower.contains('internet')) {
      return Icons.wifi_rounded;
    }
    if (lower.contains('listrik') || lower.contains('token')) {
      return Icons.bolt_rounded;
    }
    if (lower.contains('water heater') || lower.contains('air panas')) {
      return Icons.hot_tub_outlined;
    }
    if (lower.contains('parkir')) return Icons.local_parking_rounded;
    if (lower.contains('tv')) return Icons.tv_rounded;
    if (lower.contains('kulkas')) return Icons.kitchen_outlined;
    return Icons.check_circle_outline_rounded;
  }
}
