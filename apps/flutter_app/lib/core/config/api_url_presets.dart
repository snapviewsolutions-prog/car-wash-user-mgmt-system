/// Install-time API URL presets (no AWS or build-time secrets required).
class ApiUrlPreset {
  const ApiUrlPreset({
    required this.id,
    required this.label,
    required this.url,
    required this.hint,
  });

  final String id;
  final String label;
  final String url;
  final String hint;
}

const apiUrlPresets = <ApiUrlPreset>[
  ApiUrlPreset(
    id: 'docker_emulator',
    label: 'Local Docker (Android emulator)',
    url: 'http://10.0.2.2:8080',
    hint: 'API on host; Postgres + MinIO via docker compose dev',
  ),
  ApiUrlPreset(
    id: 'docker_device',
    label: 'Local Docker (physical device)',
    url: 'http://192.168.1.100:8080',
    hint: 'Replace with your PC LAN IP running dart run / docker API',
  ),
  ApiUrlPreset(
    id: 'localhost',
    label: 'Localhost (desktop / iOS sim)',
    url: 'http://127.0.0.1:8080',
    hint: 'API and Flutter on the same machine',
  ),
  ApiUrlPreset(
    id: 'aws_discovery',
    label: 'AWS Discovery (KhalidCo prod)',
    url: 'https://gylj55dkv4.execute-api.ap-south-2.amazonaws.com/prod',
    hint: 'Platform discovery stack — not the tenant API URL',
  ),
];

String normalizeApiBaseUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) {
    throw FormatException('API URL is required');
  }
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    value = 'http://$value';
  }
  final uri = Uri.parse(value);
  if (uri.host.isEmpty) {
    throw FormatException('Invalid API URL');
  }
  return uri.replace(query: null, fragment: null).toString().replaceAll(RegExp(r'/+$'), '');
}
