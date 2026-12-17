enum CastProtocol {
  googleCast,
  dlna,
  lgWebOsSsap,
  rokuEcp,
  dial,
  sonyBraviaIpControl,
}

enum TvBrand { lg, samsung, philips, philco, tcl, sony, google, roku, unknown }

class TvCompatibilityProfile {
  const TvCompatibilityProfile({
    required this.brand,
    required this.platform,
    required this.protocols,
    required this.notes,
  });

  final TvBrand brand;
  final String platform;
  final Set<CastProtocol> protocols;
  final String notes;

  bool get canReceiveMedia =>
      protocols.contains(CastProtocol.googleCast) ||
      protocols.contains(CastProtocol.dlna) ||
      protocols.contains(CastProtocol.rokuEcp);

  static TvCompatibilityProfile identify({
    String manufacturer = '',
    String model = '',
    String platform = '',
  }) {
    final identity = '$manufacturer $model $platform'.toLowerCase();
    if (_has(identity, ['sony', 'bravia'])) {
      final android = _has(identity, ['android', 'google tv']);
      return TvCompatibilityProfile(
        brand: TvBrand.sony,
        platform: android ? 'BRAVIA Android TV / Google TV' : 'BRAVIA / geração anterior',
        protocols: android
            ? {CastProtocol.googleCast, CastProtocol.dlna, CastProtocol.sonyBraviaIpControl}
            : {CastProtocol.dlna, CastProtocol.dial, CastProtocol.sonyBraviaIpControl},
        notes: 'Google Cast depende do receptor integrado; IP Control/IRCC requer ativação na TV e PSK quando configurada.',
      );
    }
    if (_has(identity, ['chromecast', 'google tv', 'android tv']) &&
        !_has(identity, ['philips', 'philco', 'lg', 'samsung', 'tcl'])) {
      return const TvCompatibilityProfile(
        brand: TvBrand.google,
        platform: 'Android TV / Google TV',
        protocols: {CastProtocol.googleCast, CastProtocol.dlna},
        notes: 'Google Cast quando o receptor estiver integrado e ativo.',
      );
    }
    if (_has(identity, ['lg', 'webos', 'web os', 'netcast'])) {
      final isWebOs = _has(identity, ['webos', 'web os']);
      return TvCompatibilityProfile(
        brand: TvBrand.lg,
        platform: isWebOs ? 'webOS' : 'NetCast / sistema LG não identificado',
        protocols: isWebOs
            ? {CastProtocol.lgWebOsSsap, CastProtocol.dlna, CastProtocol.dial}
            : {CastProtocol.dlna, CastProtocol.dial},
        notes: isWebOs
            ? 'SSAP requer pareamento aceito na televisão; DLNA depende do renderer.'
            : 'Modelos NetCast legados dependem de DLNA/DIAL disponível.',
      );
    }
    if (_has(identity, ['samsung', 'tizen', 'orsay'])) {
      return const TvCompatibilityProfile(
        brand: TvBrand.samsung,
        platform: 'Tizen / Orsay',
        protocols: {CastProtocol.dlna, CastProtocol.dial},
        notes: 'DLNA é o caminho de mídia interoperável; APIs SmartThings variam.',
      );
    }
    if (_has(identity, ['philips'])) {
      final android = _has(identity, ['android', 'google tv']);
      return TvCompatibilityProfile(
        brand: TvBrand.philips,
        platform: android ? 'Android TV / Google TV' : 'Saphi / Titan OS / Linux',
        protocols: android
            ? {CastProtocol.googleCast, CastProtocol.dlna}
            : {CastProtocol.dlna, CastProtocol.dial},
        notes: android
            ? 'Google Cast somente se o modelo tiver receptor Cast integrado.'
            : 'DLNA/DIAL dependem dos serviços expostos pelo firmware.',
      );
    }
    if (_has(identity, ['philco'])) {
      if (_has(identity, ['roku'])) {
        return const TvCompatibilityProfile(
          brand: TvBrand.philco,
          platform: 'Roku TV',
          protocols: {CastProtocol.rokuEcp, CastProtocol.dial},
          notes: 'ECP sujeito às configurações e políticas da versão Roku OS.',
        );
      }
      if (_has(identity, ['android', 'google tv'])) {
        return const TvCompatibilityProfile(
          brand: TvBrand.philco,
          platform: 'Android TV / Google TV',
          protocols: {CastProtocol.googleCast, CastProtocol.dlna},
          notes: 'Google Cast depende da presença do receptor no modelo.',
        );
      }
      return const TvCompatibilityProfile(
        brand: TvBrand.philco,
        platform: 'Linux / sistema proprietário não identificado',
        protocols: {CastProtocol.dlna},
        notes: 'DLNA só funciona se o modelo anunciar AVTransport/MediaRenderer.',
      );
    }
    if (_has(identity, ['roku'])) {
      return const TvCompatibilityProfile(
        brand: TvBrand.roku,
        platform: 'Roku OS',
        protocols: {CastProtocol.rokuEcp, CastProtocol.dial},
        notes: 'ECP sujeito às configurações e políticas da versão Roku OS.',
      );
    }
    if (_has(identity, ['tcl'])) {
      return const TvCompatibilityProfile(
        brand: TvBrand.tcl,
        platform: 'Android TV / Google TV ou Roku TV',
        protocols: {CastProtocol.googleCast, CastProtocol.dlna, CastProtocol.rokuEcp},
        notes: 'O sistema operacional precisa ser identificado antes de selecionar o driver.',
      );
    }
    return const TvCompatibilityProfile(
      brand: TvBrand.unknown,
      platform: 'Não identificado',
      protocols: {},
      notes: 'Não anunciar compatibilidade até identificar serviços e capacidades reais.',
    );
  }

  static bool _has(String text, List<String> terms) =>
      terms.any((term) => text.contains(term));
}
