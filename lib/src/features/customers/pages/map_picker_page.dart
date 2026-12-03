import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../config/app_config.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/workflow.dart';

class MapPickerPage extends StatefulWidget {
  const MapPickerPage({super.key});

  @override
  State<MapPickerPage> createState() => _MapPickerPageState();
}

class _MapPickerPageState extends State<MapPickerPage> {
  late LatLng _pin;
  late final TextEditingController _latitude;
  late final TextEditingController _longitude;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pin = Get.arguments is LatLng
        ? Get.arguments as LatLng
        : const LatLng(11.5564, 104.9282);
    _latitude = TextEditingController(text: '${_pin.latitude}');
    _longitude = TextEditingController(text: '${_pin.longitude}');
  }

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  void _confirmCoordinates() {
    if (AppConfig.hasGoogleMaps) {
      Get.back(result: _pin);
      return;
    }
    final lat = double.tryParse(_latitude.text.trim());
    final lng = double.tryParse(_longitude.text.trim());
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      setState(() {
        _error = workflowText(
          'Enter valid coordinates: latitude -90 to 90 and longitude -180 to 180.',
          'សូមបញ្ចូលកូអរដោនេត្រឹមត្រូវ៖ រយៈទទឹង -90 ដល់ 90 និងរយៈបណ្តោយ -180 ដល់ 180។',
        );
      });
      return;
    }
    setState(() => _error = null);
    Get.back(result: LatLng(lat, lng));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(workflowText('Customer location', 'ទីតាំងអតិថិជន')),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: _confirmCoordinates,
          child: Text(workflowText('USE PIN', 'ប្រើទីតាំង')),
        ),
      ],
    ),
    body: AppConfig.hasGoogleMaps
        ? GoogleMap(
            initialCameraPosition: CameraPosition(target: _pin, zoom: 15),
            markers: {
              Marker(
                markerId: const MarkerId('customer'),
                position: _pin,
                draggable: true,
                onDragEnd: (value) => setState(() => _pin = value),
              ),
            },
            onTap: (value) => setState(() => _pin = value),
            myLocationButtonEnabled: false,
          )
        : SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.map_outlined,
                      size: 64,
                      color: AppColors.teal,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      workflowText(
                        'Google Maps is disabled until GOOGLE_MAPS_API_KEY is configured. Enter coordinates manually.',
                        'ផែនទី Google Maps មិនទាន់បានកំណត់ GOOGLE_MAPS_API_KEY ទេ។ សូមបញ្ចូលកូអរដោនេដោយដៃ។',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _latitude,
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: workflowText('Latitude', 'រយៈទទឹង'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _longitude,
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: workflowText('Longitude', 'រយៈបណ្តោយ'),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _confirmCoordinates,
                      child: Text(
                        workflowText('Use coordinates', 'ប្រើកូអរដោនេ'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
  );
}
