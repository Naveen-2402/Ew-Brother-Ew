import 'dart:math' as math;

/// Places to look at the sky from. A city 100 km away moves the sky by only one degree, so the
/// nearest big one is good enough.
class City {
  const City(this.name, this.country, this.lat, this.lon);

  final String name;
  final String country;
  final double lat;
  final double lon;
}

City? cityNamed(String name) {
  for (final c in cities) {
    if (c.name == name) return c;
  }
  return null;
}

/// Where to look at the sky from: the phone's own place ([here], "13.1,80.3"), else the picked
/// [city]. null: neither is known.
City? skyPlace(String here, String city) => _placeAt(here) ?? cityNamed(city);

/// Kept to a tenth of a degree (about 11 km): the sky needs no more.
String placeText(double lat, double lon) => '${lat.toStringAsFixed(1)},${lon.toStringAsFixed(1)}';

City? _placeAt(String text) {
  final p = text.split(',');
  if (p.length != 2) return null;
  final lat = double.tryParse(p[0]);
  final lon = double.tryParse(p[1]);
  if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) return null;
  var near = cities.first;
  var best = double.infinity;
  for (final c in cities) {
    final km = _kmBetween(lat, lon, c.lat, c.lon);
    if (km < best) (near, best) = (c, km);
  }
  final name = best < 40 ? near.name : (best < 400 ? 'Near ${near.name}' : 'Your place');
  return City(name, near.country, lat, lon);
}

double _kmBetween(double lat, double lon, double lat2, double lon2) {
  final across = ((lon2 - lon + 540) % 360 - 180) * math.cos((lat + lat2) * math.pi / 360);
  return 111 * math.sqrt((lat2 - lat) * (lat2 - lat) + across * across);
}

/// Before the user has picked one: a city about where the phone's clock belongs.
City guessCity(Duration offset) {
  if (offset.inMinutes == 330) return cities.first;
  final lon = offset.inMinutes / 4;
  var best = cities.first;
  for (final c in cities) {
    if ((c.lon - lon).abs() < (best.lon - lon).abs()) best = c;
  }
  return best;
}

/// Cities whose name or country begins with [text], or has it in it.
List<City> findCities(String text) {
  final t = text.trim().toLowerCase();
  if (t.isEmpty) return cities;
  int rank(City c) {
    final name = c.name.toLowerCase();
    if (name.startsWith(t)) return 0;
    if (name.contains(t)) return 1;
    return c.country.toLowerCase().startsWith(t) ? 2 : 3;
  }

  return [
    for (var r = 0; r < 3; r++) ...cities.where((c) => rank(c) == r),
  ];
}

const cities = [
  City('Hyderabad', 'India', 17.39, 78.49),
  City('Chennai', 'India', 13.08, 80.27),
  City('Bengaluru', 'India', 12.97, 77.59),
  City('Mumbai', 'India', 19.08, 72.88),
  City('Delhi', 'India', 28.61, 77.21),
  City('Kolkata', 'India', 22.57, 88.36),
  City('Pune', 'India', 18.52, 73.86),
  City('Ahmedabad', 'India', 23.02, 72.57),
  City('Coimbatore', 'India', 11.02, 76.96),
  City('Madurai', 'India', 9.93, 78.12),
  City('Tiruchirappalli', 'India', 10.79, 78.7),
  City('Salem', 'India', 11.66, 78.15),
  City('Tirunelveli', 'India', 8.71, 77.76),
  City('Erode', 'India', 11.34, 77.72),
  City('Vellore', 'India', 12.92, 79.13),
  City('Thanjavur', 'India', 10.79, 79.14),
  City('Puducherry', 'India', 11.94, 79.81),
  City('Kochi', 'India', 9.93, 76.27),
  City('Thiruvananthapuram', 'India', 8.52, 76.94),
  City('Kozhikode', 'India', 11.26, 75.78),
  City('Mysuru', 'India', 12.3, 76.64),
  City('Mangaluru', 'India', 12.91, 74.86),
  City('Hubballi', 'India', 15.36, 75.12),
  City('Vijayawada', 'India', 16.51, 80.65),
  City('Visakhapatnam', 'India', 17.69, 83.22),
  City('Tirupati', 'India', 13.63, 79.42),
  City('Warangal', 'India', 17.97, 79.59),
  City('Nagpur', 'India', 21.15, 79.09),
  City('Nashik', 'India', 20.0, 73.79),
  City('Goa', 'India', 15.49, 73.83),
  City('Surat', 'India', 21.17, 72.83),
  City('Vadodara', 'India', 22.31, 73.18),
  City('Rajkot', 'India', 22.3, 70.8),
  City('Indore', 'India', 22.72, 75.86),
  City('Bhopal', 'India', 23.26, 77.41),
  City('Jaipur', 'India', 26.91, 75.79),
  City('Jodhpur', 'India', 26.24, 73.02),
  City('Udaipur', 'India', 24.58, 73.71),
  City('Lucknow', 'India', 26.85, 80.95),
  City('Kanpur', 'India', 26.45, 80.33),
  City('Agra', 'India', 27.18, 78.01),
  City('Varanasi', 'India', 25.32, 82.97),
  City('Prayagraj', 'India', 25.44, 81.85),
  City('Patna', 'India', 25.59, 85.14),
  City('Ranchi', 'India', 23.34, 85.31),
  City('Raipur', 'India', 21.25, 81.63),
  City('Bhubaneswar', 'India', 20.3, 85.82),
  City('Guwahati', 'India', 26.14, 91.74),
  City('Shillong', 'India', 25.58, 91.89),
  City('Imphal', 'India', 24.82, 93.94),
  City('Chandigarh', 'India', 30.73, 76.78),
  City('Amritsar', 'India', 31.63, 74.87),
  City('Ludhiana', 'India', 30.9, 75.86),
  City('Dehradun', 'India', 30.32, 78.03),
  City('Shimla', 'India', 31.1, 77.17),
  City('Srinagar', 'India', 34.08, 74.8),
  City('Jammu', 'India', 32.73, 74.86),
  City('Leh', 'India', 34.15, 77.58),
  City('Port Blair', 'India', 11.62, 92.73),
  City('Colombo', 'Sri Lanka', 6.93, 79.85),
  City('Jaffna', 'Sri Lanka', 9.66, 80.01),
  City('Kandy', 'Sri Lanka', 7.29, 80.63),
  City('Kathmandu', 'Nepal', 27.72, 85.32),
  City('Dhaka', 'Bangladesh', 23.81, 90.41),
  City('Chattogram', 'Bangladesh', 22.36, 91.78),
  City('Karachi', 'Pakistan', 24.86, 67.01),
  City('Lahore', 'Pakistan', 31.55, 74.34),
  City('Islamabad', 'Pakistan', 33.68, 73.05),
  City('Thimphu', 'Bhutan', 27.47, 89.64),
  City('Male', 'Maldives', 4.18, 73.51),
  City('Kabul', 'Afghanistan', 34.56, 69.21),
  City('Dubai', 'United Arab Emirates', 25.2, 55.27),
  City('Abu Dhabi', 'United Arab Emirates', 24.45, 54.38),
  City('Riyadh', 'Saudi Arabia', 24.71, 46.68),
  City('Jeddah', 'Saudi Arabia', 21.49, 39.19),
  City('Doha', 'Qatar', 25.29, 51.53),
  City('Kuwait City', 'Kuwait', 29.38, 47.99),
  City('Muscat', 'Oman', 23.59, 58.41),
  City('Manama', 'Bahrain', 26.23, 50.59),
  City('Tehran', 'Iran', 35.69, 51.39),
  City('Baghdad', 'Iraq', 33.31, 44.37),
  City('Jerusalem', 'Israel', 31.77, 35.21),
  City('Amman', 'Jordan', 31.95, 35.93),
  City('Istanbul', 'Turkey', 41.01, 28.98),
  City('Ankara', 'Turkey', 39.93, 32.86),
  City('Singapore', 'Singapore', 1.35, 103.82),
  City('Kuala Lumpur', 'Malaysia', 3.14, 101.69),
  City('Penang', 'Malaysia', 5.41, 100.33),
  City('Jakarta', 'Indonesia', -6.21, 106.85),
  City('Bali', 'Indonesia', -8.65, 115.22),
  City('Bangkok', 'Thailand', 13.76, 100.5),
  City('Hanoi', 'Vietnam', 21.03, 105.85),
  City('Ho Chi Minh City', 'Vietnam', 10.82, 106.63),
  City('Yangon', 'Myanmar', 16.87, 96.2),
  City('Manila', 'Philippines', 14.6, 120.98),
  City('Beijing', 'China', 39.9, 116.41),
  City('Shanghai', 'China', 31.23, 121.47),
  City('Hong Kong', 'China', 22.32, 114.17),
  City('Taipei', 'Taiwan', 25.03, 121.57),
  City('Tokyo', 'Japan', 35.68, 139.69),
  City('Osaka', 'Japan', 34.69, 135.5),
  City('Seoul', 'South Korea', 37.57, 126.98),
  City('Almaty', 'Kazakhstan', 43.24, 76.89),
  City('Tashkent', 'Uzbekistan', 41.3, 69.24),
  City('Moscow', 'Russia', 55.76, 37.62),
  City('Saint Petersburg', 'Russia', 59.93, 30.34),
  City('London', 'United Kingdom', 51.51, -0.13),
  City('Manchester', 'United Kingdom', 53.48, -2.24),
  City('Birmingham', 'United Kingdom', 52.49, -1.89),
  City('Edinburgh', 'United Kingdom', 55.95, -3.19),
  City('Dublin', 'Ireland', 53.35, -6.26),
  City('Paris', 'France', 48.86, 2.35),
  City('Lyon', 'France', 45.76, 4.84),
  City('Berlin', 'Germany', 52.52, 13.41),
  City('Munich', 'Germany', 48.14, 11.58),
  City('Frankfurt', 'Germany', 50.11, 8.68),
  City('Hamburg', 'Germany', 53.55, 9.99),
  City('Amsterdam', 'Netherlands', 52.37, 4.9),
  City('Brussels', 'Belgium', 50.85, 4.35),
  City('Zurich', 'Switzerland', 47.38, 8.54),
  City('Vienna', 'Austria', 48.21, 16.37),
  City('Rome', 'Italy', 41.9, 12.5),
  City('Milan', 'Italy', 45.46, 9.19),
  City('Madrid', 'Spain', 40.42, -3.7),
  City('Barcelona', 'Spain', 41.39, 2.17),
  City('Lisbon', 'Portugal', 38.72, -9.14),
  City('Warsaw', 'Poland', 52.23, 21.01),
  City('Prague', 'Czechia', 50.08, 14.44),
  City('Budapest', 'Hungary', 47.5, 19.04),
  City('Bucharest', 'Romania', 44.43, 26.1),
  City('Athens', 'Greece', 37.98, 23.73),
  City('Kyiv', 'Ukraine', 50.45, 30.52),
  City('Stockholm', 'Sweden', 59.33, 18.07),
  City('Oslo', 'Norway', 59.91, 10.75),
  City('Copenhagen', 'Denmark', 55.68, 12.57),
  City('Helsinki', 'Finland', 60.17, 24.94),
  City('Reykjavik', 'Iceland', 64.15, -21.94),
  City('Cairo', 'Egypt', 30.04, 31.24),
  City('Nairobi', 'Kenya', -1.29, 36.82),
  City('Dar es Salaam', 'Tanzania', -6.79, 39.21),
  City('Addis Ababa', 'Ethiopia', 9.03, 38.74),
  City('Lagos', 'Nigeria', 6.52, 3.38),
  City('Accra', 'Ghana', 5.6, -0.19),
  City('Johannesburg', 'South Africa', -26.2, 28.05),
  City('Cape Town', 'South Africa', -33.92, 18.42),
  City('Durban', 'South Africa', -29.86, 31.02),
  City('Casablanca', 'Morocco', 33.57, -7.59),
  City('Port Louis', 'Mauritius', -20.16, 57.5),
  City('New York', 'United States', 40.71, -74.01),
  City('Chicago', 'United States', 41.88, -87.63),
  City('Denver', 'United States', 39.74, -104.99),
  City('Los Angeles', 'United States', 34.05, -118.24),
  City('San Francisco', 'United States', 37.77, -122.42),
  City('Seattle', 'United States', 47.61, -122.33),
  City('Dallas', 'United States', 32.78, -96.8),
  City('Houston', 'United States', 29.76, -95.37),
  City('Austin', 'United States', 30.27, -97.74),
  City('Atlanta', 'United States', 33.75, -84.39),
  City('Boston', 'United States', 42.36, -71.06),
  City('Washington', 'United States', 38.91, -77.04),
  City('Miami', 'United States', 25.76, -80.19),
  City('Phoenix', 'United States', 33.45, -112.07),
  City('Minneapolis', 'United States', 44.98, -93.27),
  City('Detroit', 'United States', 42.33, -83.05),
  City('Honolulu', 'United States', 21.31, -157.86),
  City('Anchorage', 'United States', 61.22, -149.9),
  City('Toronto', 'Canada', 43.65, -79.38),
  City('Montreal', 'Canada', 45.5, -73.57),
  City('Calgary', 'Canada', 51.05, -114.07),
  City('Vancouver', 'Canada', 49.28, -123.12),
  City('Halifax', 'Canada', 44.65, -63.58),
  City('Mexico City', 'Mexico', 19.43, -99.13),
  City('Sao Paulo', 'Brazil', -23.55, -46.63),
  City('Rio de Janeiro', 'Brazil', -22.91, -43.17),
  City('Buenos Aires', 'Argentina', -34.6, -58.38),
  City('Santiago', 'Chile', -33.45, -70.67),
  City('Lima', 'Peru', -12.05, -77.04),
  City('Bogota', 'Colombia', 4.71, -74.07),
  City('Sydney', 'Australia', -33.87, 151.21),
  City('Melbourne', 'Australia', -37.81, 144.96),
  City('Brisbane', 'Australia', -27.47, 153.03),
  City('Adelaide', 'Australia', -34.93, 138.6),
  City('Perth', 'Australia', -31.95, 115.86),
  City('Darwin', 'Australia', -12.46, 130.84),
  City('Auckland', 'New Zealand', -36.85, 174.76),
  City('Wellington', 'New Zealand', -41.29, 174.78),
  City('Suva', 'Fiji', -18.14, 178.44),
];
