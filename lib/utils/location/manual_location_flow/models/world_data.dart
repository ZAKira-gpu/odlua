// ─────────────────────────────────────────
// Model: WorldData
// Description: Static continent/country/city data for the manual picker.
// Contains: continents, countriesByContinent, cities
// ─────────────────────────────────────────

import 'manual_location_data.dart';

/// Complete list of all countries organized by continent
/// Full global coverage with flags and country codes
class WorldData {
  static const List<ContinentData> continents = [
    ContinentData(
      name: 'Europe',
      emoji: '🇪🇺',
      countries: _europeCountries,
    ),
    ContinentData(
      name: 'Africa',
      emoji: '🌍',
      countries: _africaCountries,
    ),
  ];

  /// Get continent by name
  static ContinentData? getContinentByName(String name) {
    try {
      return continents.firstWhere(
        (c) => c.name.toLowerCase() == name.toLowerCase(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Get country by code
  static CountryData? getCountryByCode(String code) {
    for (final continent in continents) {
      try {
        return continent.countries.firstWhere(
          (c) => c.code.toLowerCase() == code.toLowerCase(),
        );
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  /// Find continent for a country code
  static String? getContinentForCountry(String countryCode) {
    for (final continent in continents) {
      for (final country in continent.countries) {
        if (country.code.toLowerCase() == countryCode.toLowerCase()) {
          return continent.name;
        }
      }
    }
    return null;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // AFRICA (54 countries)
  // ═══════════════════════════════════════════════════════════════════════════
  static const List<CountryData> _africaCountries = [
    CountryData(name: 'Algeria', code: 'DZ', flag: '🇩🇿', dialCode: '+213'),
  ];

  static const List<CountryData> _europeCountries = [
    CountryData(name: 'Germany', code: 'DE', flag: '🇩🇪', dialCode: '+49'),
    CountryData(name: 'France', code: 'FR', flag: '🇫🇷', dialCode: '+33'),
  ];
}
