import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:royal_pro_flutter/services/ad_consent_service.dart';

void main() {
  test('ad requests use child treatment and the G content ceiling', () {
    final configuration = AdConsentService.familySafeRequestConfiguration();

    expect(configuration.ageRestrictedTreatment, AgeRestrictedTreatment.child);
    expect(configuration.maxAdContentRating, MaxAdContentRating.g);
  });
}
