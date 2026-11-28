import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../config/app_config.dart';

class MapPickerPage extends StatefulWidget {
  const MapPickerPage({super.key});
  @override
  State<MapPickerPage> createState() => _MapPickerPageState();
}

class _MapPickerPageState extends State<MapPickerPage> {
  late LatLng pin;
  late final TextEditingController latitude, longitude;
  @override
  void initState() {
    super.initState();
    pin = Get.arguments as LatLng? ?? const LatLng(11.5564, 104.9282);
    latitude = TextEditingController(text: '${pin.latitude}');
    longitude = TextEditingController(text: '${pin.longitude}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Customer location'),
      actions: [
        TextButton(
          onPressed: () => Get.back(result: pin),
          child: const Text('USE PIN'),
        ),
      ],
    ),
    body: AppConfig.hasGoogleMaps
        ? GoogleMap(
            initialCameraPosition: CameraPosition(target: pin, zoom: 15),
            markers: {
              Marker(
                markerId: const MarkerId('customer'),
                position: pin,
                draggable: true,
                onDragEnd: (value) => setState(() => pin = value),
              ),
            },
            onTap: (value) => setState(() => pin = value),
            myLocationButtonEnabled: false,
          )
        : Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(Icons.map_outlined, size: 64),
                const SizedBox(height: 12),
                const Text(
                  'Google Maps is disabled until GOOGLE_MAPS_API_KEY is configured. Enter coordinates manually.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: latitude,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Latitude'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: longitude,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Longitude'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    final lat = double.tryParse(latitude.text),
                        lng = double.tryParse(longitude.text);
                    if (lat != null && lng != null) {
                      Get.back(result: LatLng(lat, lng));
                    }
                  },
                  child: const Text('Use coordinates'),
                ),
              ],
            ),
          ),
  );
}
