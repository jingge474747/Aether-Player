import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/saved_server.dart';
import '../services/storage_service.dart';
import '../services/secure_storage_service.dart';
import 'auth_provider.dart';

final secureStorageServiceProvider = Provider<SecureStorageService>(
  (ref) => SecureStorageService(),
);

class SavedServersNotifier extends StateNotifier<List<SavedServer>> {
  final StorageService _storage;
  final SecureStorageService _secureStorage;
  bool _loaded = false;

  SavedServersNotifier(this._storage, this._secureStorage) : super(const []);

  Future<void> load() async {
    state = await _storage.getSavedServers();
    _loaded = true;
  }

  Future<void> _ensureLoaded() async {
    if (!_loaded) {
      await load();
    }
  }

  Future<void> addServer(SavedServer server, String password) async {
    await _ensureLoaded();
    await _secureStorage.savePassword(server.id, password);
    final idx = state.indexWhere((s) => s.id == server.id);
    if (idx >= 0) {
      final next = [...state];
      next[idx] = server;
      state = next;
    } else {
      state = [...state, server];
    }
    await _storage.saveServers(state);
  }

  Future<void> removeServer(String serverId) async {
    await _ensureLoaded();
    await _secureStorage.deletePassword(serverId);
    state = state.where((s) => s.id != serverId).toList();
    await _storage.saveServers(state);
  }

  Future<String?> getPassword(String serverId) async {
    return _secureStorage.getPassword(serverId);
  }

  Future<void> updateLastLogin(String serverId) async {
    await _ensureLoaded();
    state = state.map((s) {
      if (s.id == serverId) {
        return s.copyWith(lastLoginAt: DateTime.now());
      }
      return s;
    }).toList();
    await _storage.saveServers(state);
  }
}

final savedServersProvider =
    StateNotifierProvider<SavedServersNotifier, List<SavedServer>>((ref) {
  return SavedServersNotifier(
    ref.read(storageServiceProvider),
    ref.read(secureStorageServiceProvider),
  );
});
