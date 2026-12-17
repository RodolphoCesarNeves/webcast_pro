import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/domain/tv_compatibility_profile.dart';

void main() {
  group('TV compatibility matrix', () {
    test('LG webOS exposes SSAP and DLNA', () {
      final p = TvCompatibilityProfile.identify(manufacturer: 'LG Electronics', platform: 'webOS');
      expect(p.brand, TvBrand.lg);
      expect(p.protocols, containsAll([CastProtocol.lgWebOsSsap, CastProtocol.dlna]));
    });
    test('LG NetCast legacy uses DLNA and DIAL only', () {
      final p = TvCompatibilityProfile.identify(manufacturer: 'LG', platform: 'NetCast');
      expect(p.protocols, contains(CastProtocol.dlna));
      expect(p.protocols, isNot(contains(CastProtocol.lgWebOsSsap)));
    });
    test('Samsung Tizen and Orsay use interoperable DLNA profile', () {
      for (final platform in ['Tizen', 'Orsay']) {
        final p = TvCompatibilityProfile.identify(manufacturer: 'Samsung', platform: platform);
        expect(p.brand, TvBrand.samsung);
        expect(p.protocols, contains(CastProtocol.dlna));
      }
    });
    test('Philips Android TV selects Google Cast', () {
      final p = TvCompatibilityProfile.identify(manufacturer: 'Philips', platform: 'Android TV');
      expect(p.brand, TvBrand.philips);
      expect(p.protocols, contains(CastProtocol.googleCast));
    });
    test('Philco Roku and Android variants select the matching driver', () {
      final roku = TvCompatibilityProfile.identify(manufacturer: 'Philco', platform: 'Roku TV');
      final android = TvCompatibilityProfile.identify(manufacturer: 'Philco', platform: 'Android TV');
      expect(roku.protocols, contains(CastProtocol.rokuEcp));
      expect(android.protocols, contains(CastProtocol.googleCast));
    });
    test('Sony BRAVIA Android TV exposes Cast, DLNA and IP Control', () {
      final p = TvCompatibilityProfile.identify(
        manufacturer: 'Sony Corporation',
        model: 'BRAVIA XR',
        platform: 'Google TV',
      );
      expect(p.brand, TvBrand.sony);
      expect(p.protocols, containsAll([
        CastProtocol.googleCast,
        CastProtocol.dlna,
        CastProtocol.sonyBraviaIpControl,
      ]));
    });
    test('Sony BRAVIA legacy exposes DLNA and IP Control without assuming Cast', () {
      final p = TvCompatibilityProfile.identify(
        manufacturer: 'Sony',
        model: 'BRAVIA KDL',
        platform: 'Linux',
      );
      expect(p.brand, TvBrand.sony);
      expect(p.protocols, contains(CastProtocol.dlna));
      expect(p.protocols, contains(CastProtocol.sonyBraviaIpControl));
      expect(p.protocols, isNot(contains(CastProtocol.googleCast)));
    });
    test('unknown platform is not advertised as compatible', () {
      final p = TvCompatibilityProfile.identify(manufacturer: 'Unknown');
      expect(p.canReceiveMedia, isFalse);
      expect(p.protocols, isEmpty);
    });
  });
}
