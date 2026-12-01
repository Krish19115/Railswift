import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/rail_models.dart';

class RailApi {
  RailApi({http.Client? client, FlutterSecureStorage? storage})
      : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();

  final http.Client _client;
  final FlutterSecureStorage _storage;
  String? _access;
  String? _refresh;

  Future<void> restoreSession() async {
    _access = await _storage.read(key: 'access');
    _refresh = await _storage.read(key: 'refresh');
    if (_access != null) {
      try {
        await request('GET', '/auth/profile/');
      } catch (_) {
        await signOut();
      }
    }
  }

  bool get isSignedIn => _access != null;

  Future<Map<String, dynamic>> health() async => (await request('GET', '/health/', auth: false)) as Map<String, dynamic>;

  Future<List<Station>> searchStations(String query) async {
    final payload = await request('GET', '/stations/?${Uri(queryParameters: {'search': query}).query}', auth: false) as List<dynamic>;
    return payload.map((item) => Station.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<List<TrainMatch>> searchTrains(String from, String to, String date) async {
    final query = Uri(queryParameters: {'from': from, 'to': to, 'date': date}).query;
    final payload = await request('GET', '/trains/between/?$query', auth: false) as Map<String, dynamic>;
    return (payload['results'] as List<dynamic>).map((item) => TrainMatch.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<void> signIn(String email, String password) async {
    final tokens = await request('POST', '/auth/login/', auth: false, body: {'username': email, 'password': password}) as Map<String, dynamic>;
    await _saveTokens(tokens);
  }

  Future<void> register(String username, String email, String password) async {
    final payload = await request('POST', '/auth/register/', auth: false, body: {'username': username, 'email': email, 'password': password}) as Map<String, dynamic>;
    await _saveTokens(payload['tokens'] as Map<String, dynamic>);
  }

  Future<List<SavedJourney>> savedJourneys() async {
    final payload = await request('GET', '/saved-journeys/') as List<dynamic>;
    return payload.map((item) => SavedJourney.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<void> saveJourney(String from, String to, String date) async {
    await request('POST', '/saved-journeys/', body: {'source_code': from, 'destination_code': to, 'journey_date': date});
  }

  Future<void> deleteJourney(int id) async => request('DELETE', '/saved-journeys/$id/');

  Future<List<BookingPlan>> bookingPlans() async {
    final payload = await request('GET', '/booking-plans/') as List<dynamic>;
    return payload.map((item) => BookingPlan.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<BookingPlan> createBookingPlan({required String source, required String destination, required String date, required String travelClass, required String quota, String label = ''}) async {
    final payload = await request('POST', '/booking-plans/', body: {
      'source_code': source,
      'destination_code': destination,
      'journey_date': date,
      'preferred_class': travelClass,
      'quota': quota,
      'label': label,
    }) as Map<String, dynamic>;
    return BookingPlan.fromJson(payload);
  }

  Future<BookingPlan> updateBookingPlan(int id, String status) async {
    final payload = await request('PATCH', '/booking-plans/$id/', body: {'status': status}) as Map<String, dynamic>;
    return BookingPlan.fromJson(payload);
  }

  Future<void> deleteBookingPlan(int id) async => request('DELETE', '/booking-plans/$id/');

  Future<BookingReminder> createBookingReminder(int id, DateTime remindAt) async {
    final payload = await request('POST', '/booking-plans/$id/reminders/', body: {'remind_at': remindAt.toUtc().toIso8601String()}) as Map<String, dynamic>;
    return BookingReminder.fromJson(payload);
  }

  Future<List<NotificationLog>> notifications() async {
    final payload = await request('GET', '/notifications/') as List<dynamic>;
    return payload.map((item) => NotificationLog.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<void> signOut() async {
    if (_access != null && _refresh != null) {
      try { await request('POST', '/auth/logout/', body: {'refresh': _refresh}, retryRefresh: false); } catch (_) {}
    }
    _access = null;
    _refresh = null;
    await _storage.deleteAll();
  }

  Future<void> _saveTokens(Map<String, dynamic> tokens) async {
    _access = tokens['access'] as String?;
    _refresh = tokens['refresh'] as String? ?? _refresh;
    if (_access == null || _refresh == null) {
      throw Exception('The API did not return a valid session.');
    }
    await _storage.write(key: 'access', value: _access);
    await _storage.write(key: 'refresh', value: _refresh);
  }

  Future<dynamic> request(String method, String path, {bool auth = true, Map<String, dynamic>? body, bool retryRefresh = true}) async {
    Future<http.Response> send() {
      final request = http.Request(method, Uri.parse('${ApiConfig.baseUrl}$path'));
      request.headers.addAll({'Content-Type': 'application/json', if (auth && _access != null) 'Authorization': 'Bearer $_access'});
      if (body != null) request.body = jsonEncode(body);
      return _client.send(request).then(http.Response.fromStream);
    }

    var response = await send().timeout(const Duration(seconds: 12));
    if (response.statusCode == 401 && auth && retryRefresh && _refresh != null) {
      try {
        final refreshed = await _client.post(Uri.parse('${ApiConfig.baseUrl}/auth/refresh/'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'refresh': _refresh})).timeout(const Duration(seconds: 10));
        if (refreshed.statusCode == 200) {
          await _saveTokens(jsonDecode(refreshed.body) as Map<String, dynamic>);
          response = await send().timeout(const Duration(seconds: 12));
        }
      } catch (_) {}
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      dynamic payload;
      try { payload = jsonDecode(response.body); } catch (_) {}
      var message = 'Request failed (${response.statusCode}).';
      if (payload is Map<String, dynamic>) {
        if (payload['detail'] is String) {
          message = payload['detail'] as String;
        } else if (payload.isNotEmpty) {
          final first = payload.values.first;
          message = first is List && first.isNotEmpty ? first.first.toString() : first.toString();
        }
      }
      throw Exception(message);
    }
    if (response.statusCode == 204 || response.body.isEmpty) return null;
    return jsonDecode(response.body);
  }

  void close() => _client.close();
}
