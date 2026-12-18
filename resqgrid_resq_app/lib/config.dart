class AppConfig {
  /// Hosted Worker API. Override with --dart-define for another environment.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://resqgrid-api.bibekgorai2002.workers.dev/api',
  );
}
