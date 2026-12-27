import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const _scopes = ['https://www.googleapis.com/auth/calendar', 'https://www.googleapis.com/auth/contacts'];
const _st = FlutterSecureStorage();

void _open(String url) {
  if (Platform.isAndroid || Platform.isIOS) {
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).ignore();
  } else if (Platform.isWindows) {
    Process.start('rundll32', ['url.dll,FileProtocolHandler', url]);
  } else {
    Process.start(Platform.isMacOS ? 'open' : 'xdg-open', [url]);
  }
}

/// Connexion à Google (OAuth « application de bureau ») ; les jetons sont stockés chiffrés.
class GoogleAuth {
  static final GoogleAuth shared = GoogleAuth(); // même connexion pour Calendrier et Contacts
  AuthClient? client;

  Future<(String, String)?> loadIds() async {
    final i = await _st.read(key: 'g_id'), s = await _st.read(key: 'g_secret');
    return i == null || s == null || i.isEmpty || s.isEmpty ? null : (i, s);
  }

  Future<void> saveIds(String id, String secret) async {
    await _st.write(key: 'g_id', value: id.trim());
    await _st.write(key: 'g_secret', value: secret.trim());
  }

  Future<bool> restore() async {
    try {
      final ids = await loadIds();
      final cr = await _st.read(key: 'g_cred');
      if (ids == null || cr == null) return false;
      final j = jsonDecode(cr);
      final creds = AccessCredentials(AccessToken('Bearer', j['t'], DateTime.parse(j['e']).toUtc()), j['r'], _scopes);
      client = autoRefreshingClient(ClientId(ids.$1, ids.$2), creds, http.Client());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signIn() async {
    final ids = await loadIds();
    if (ids == null) throw 'Identifiants Google manquants';
    final base = http.Client();
    final id = ClientId(ids.$1, ids.$2);
    final creds = await obtainAccessCredentialsViaUserConsent(id, _scopes, base, _open)
        .timeout(
      const Duration(minutes: 5),
      onTimeout: () => throw 'Délai dépassé : la connexion Google n’a pas abouti.',
    );
    if (creds.refreshToken == null) throw 'Google n’a pas fourni de jeton de renouvellement';
    await _st.write(key: 'g_cred', value: jsonEncode({'t': creds.accessToken.data, 'e': creds.accessToken.expiry.toIso8601String(), 'r': creds.refreshToken}));
    client = autoRefreshingClient(id, creds, base);
  }

  Future<void> signOut() async {
    await _st.delete(key: 'g_cred');
    client?.close();
    client = null;
  }
}
