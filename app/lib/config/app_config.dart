/// Configuración inyectada al compilar, igual que en celulares-platform:
///
/// `--dart-define=SOAT_API_URL=https://<dominio>/soat`
/// `--dart-define=SOAT_APP_TOKEN=...`
///
/// Sin SOAT_API_URL la app usa un servicio simulado y no sube nada.
class AppConfig {
  static const String apiUrl = String.fromEnvironment(
    'SOAT_API_URL',
    defaultValue: 'mock',
  );
  static const String appToken = String.fromEnvironment('SOAT_APP_TOKEN');
  static const String appVersion = '1.2.0';

  static bool get useMock => apiUrl == 'mock';
}
