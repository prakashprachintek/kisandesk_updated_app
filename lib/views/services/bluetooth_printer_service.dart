import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A paired Bluetooth device the user can print to.
class PrinterDevice {
  final String name;
  final String macAddress;

  const PrinterDevice({required this.name, required this.macAddress});
}

/// Thin wrapper around `print_bluetooth_thermal` — handles the Android
/// 12+ runtime Bluetooth permissions, listing paired printers, and
/// remembering the last-used printer (via SharedPreferences) so returning
/// to print again doesn't require re-picking a device every time.
class BluetoothPrinterService {
  static const _kLastPrinterMacKey = 'last_bluetooth_printer_mac';

  /// Requests BLUETOOTH_CONNECT/BLUETOOTH_SCAN on Android 12+ (a no-op,
  /// already-granted result on older Android where these don't apply).
  /// No location permission is requested — `neverForLocation` on the scan
  /// permission (see AndroidManifest.xml) means it isn't needed here.
  static Future<bool> requestPermissions() async {
    final statuses = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();
    return statuses.values.every((s) => s.isGranted || s.isLimited);
  }

  static Future<List<PrinterDevice>> getPairedDevices() async {
    final devices = await PrintBluetoothThermal.pairedBluetooths;
    return devices
        .map((d) => PrinterDevice(name: d.name, macAddress: d.macAdress))
        .toList();
  }

  static Future<String?> getLastPrinterMac() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLastPrinterMacKey);
  }

  static Future<void> _rememberPrinter(String macAddress) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastPrinterMacKey, macAddress);
  }

  /// Always disconnects and reconnects fresh, then writes the given
  /// ESC/POS bytes. Returns true only if both the (re)connect and the
  /// write succeeded.
  ///
  /// Deliberately does NOT reuse an existing `connectionStatus == true`
  /// link: on real hardware, that status can go stale (the printer
  /// auto-sleeps, drops the radio link, or was power-cycled) while
  /// Android's cached socket state still reports connected — a write
  /// against that dead socket can return success at the app level
  /// without a single byte reaching the printer. A fresh connect on
  /// every print costs a little time but actually proves the link is
  /// live right before sending.
  static Future<bool> printBytes({
    required String macAddress,
    required List<int> bytes,
  }) async {
    await PrintBluetoothThermal.disconnect;
    final connected =
        await PrintBluetoothThermal.connect(macPrinterAddress: macAddress);
    debugPrint('[BluetoothPrinter] connect($macAddress) -> $connected');
    if (!connected) return false;

    await _rememberPrinter(macAddress);
    final written = await PrintBluetoothThermal.writeBytes(bytes);
    debugPrint('[BluetoothPrinter] writeBytes(${bytes.length} bytes) -> $written');
    return written;
  }

  static Future<void> disconnect() => PrintBluetoothThermal.disconnect;
}
