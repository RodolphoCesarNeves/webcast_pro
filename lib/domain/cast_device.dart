class CastDevice {
  const CastDevice({
    required this.name,
    required this.address,
    required this.port,
    required this.protocol,
    this.location,
    this.manufacturer,
    this.model,
    this.platform,
    this.supportedProtocols = const [],
  });

  final String name;
  final String address;
  final int port;
  final String protocol;
  final Uri? location;
  final String? manufacturer;
  final String? model;
  final String? platform;
  final List<String> supportedProtocols;

  String get endpoint => '$address:$port';
}
