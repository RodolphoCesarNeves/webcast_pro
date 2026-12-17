class CastDevice {
  const CastDevice({
    required this.name,
    required this.address,
    required this.port,
    required this.protocol,
    this.location,
  });

  final String name;
  final String address;
  final int port;
  final String protocol;
  final Uri? location;

  String get endpoint => '$address:$port';
}
