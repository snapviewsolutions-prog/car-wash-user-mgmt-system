import 'package:postgres/postgres.dart';

import '../config/env.dart';

/// Holds a Postgres connection that can be replaced after idle disconnects.
class ConnectionHolder {
  ConnectionHolder(this._endpoint, this._settings);

  final Endpoint _endpoint;
  final ConnectionSettings _settings;
  Connection? _connection;

  Connection get connection {
    final conn = _connection;
    if (conn == null) {
      throw StateError('Database connection is not open.');
    }
    return conn;
  }

  Future<void> connect() async {
    _connection = await Connection.open(_endpoint, settings: _settings);
  }

  /// Pings the database and opens a fresh connection when the current one died.
  Future<void> ensureOpen() async {
    final current = _connection;
    if (current != null) {
      try {
        await current.execute('SELECT 1');
        return;
      } catch (_) {
        try {
          await current.close();
        } catch (_) {
          // Ignore close errors on a dead connection.
        }
        _connection = null;
      }
    }
    await connect();
  }

  Future<void> close() async {
    final current = _connection;
    _connection = null;
    if (current != null) {
      await current.close();
    }
  }
}

class Database {
  Database(this.holder);

  final ConnectionHolder holder;

  Connection get connection => holder.connection;

  Future<void> ensureOpen() => holder.ensureOpen();

  Future<void> close() => holder.close();

  static Future<Database> open() async {
    final uri = Uri.parse(Env.databaseUrl);
    final credentials = uri.userInfo.split(':');

    final holder = ConnectionHolder(
      Endpoint(
        host: uri.host,
        port: uri.hasPort ? uri.port : 5432,
        database: uri.pathSegments.first,
        username: credentials.first,
        password: credentials.length > 1 ? credentials[1] : null,
      ),
      const ConnectionSettings(sslMode: SslMode.disable),
    );
    await holder.connect();
    return Database(holder);
  }
}
