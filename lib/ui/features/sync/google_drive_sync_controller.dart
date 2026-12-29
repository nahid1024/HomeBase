import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/services/backup_service.dart';
import '../../../data/services/google_drive_auth_service.dart';
import '../../../data/services/google_drive_remote_store.dart';
import '../../../data/services/sync_change_tracker.dart';
import '../../../data/services/sync_merge_engine.dart';

enum GoogleDriveSyncState { disconnected, idle, syncing, error }

class GoogleDriveSyncController extends ChangeNotifier {
  GoogleDriveSyncController({
    required this._authService,
    required this._remoteStore,
    required this._backupService,
    required this._changeTracker,
    required this._prefs,
    this._onBeforeSync,
    this._onRemoteApplied,
    DateTime Function()? nowProvider,
    this._debounceDuration = const Duration(seconds: 5),
    Duration? periodicInterval = const Duration(minutes: 15),
  }) : _nowProvider = nowProvider ?? DateTime.now,
       _periodicInterval = (periodicInterval != null && periodicInterval > Duration.zero)
           ? periodicInterval
           : null {
    _changeTracker.addListener(_handleLocalChange);
  }

  static const String _kEnabled = 'hb.sync.enabled';
  static const String _kAccountEmail = 'hb.sync.accountEmail';
  static const String _kAccountName = 'hb.sync.accountName';
  static const String _kLastSyncedAt = 'hb.sync.lastSyncedAt';
  static const String _kDeviceId = 'hb.sync.deviceId';
  static const String _kRemoteFileId = 'hb.sync.remoteFileId';

  final GoogleDriveAuthService _authService;
  final GoogleDriveRemoteStore _remoteStore;
  final BackupService _backupService;
  final SyncChangeTracker _changeTracker;
  final SharedPreferences _prefs;
  final Future<void> Function()? _onBeforeSync;
  final Future<void> Function()? _onRemoteApplied;
  final DateTime Function() _nowProvider;
  final Duration _debounceDuration;
  Duration? _periodicInterval;

  GoogleDriveSyncState _state = GoogleDriveSyncState.disconnected;
  GoogleDriveAccount? _account;
  DateTime? _lastSyncedAt;
  String? _lastError;
  Timer? _debounceTimer;
  Timer? _periodicTimer;
  Future<bool>? _inFlightSync;
  bool _pendingSyncAfterFlight = false;
  bool _disposed = false;

  GoogleDriveSyncState get state => _state;
  GoogleDriveAccount? get account => _account;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  bool get isConnected => _state != GoogleDriveSyncState.disconnected;
  bool get isSyncing => _state == GoogleDriveSyncState.syncing;
  bool get isAuthSupported => _authService.isSupported;
  Duration? get periodicInterval => _periodicInterval;

  void setPeriodicInterval(Duration? interval) {
    final normalized =
        (interval != null && interval > Duration.zero) ? interval : null;
    if (_periodicInterval == normalized) return;
    _periodicInterval = normalized;
    if (isConnected) {
      _startPeriodicTimer();
    }
    notifyListeners();
  }

  String get _deviceId {
    final existing = _prefs.getString(_kDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final rand = Random().nextInt(1 << 30).toRadixString(36);
    final generated =
        'hb-${_nowProvider().toUtc().millisecondsSinceEpoch.toRadixString(36)}-$rand';
    unawaited(_prefs.setString(_kDeviceId, generated));
    return generated;
  }

  Future<void> init() async {
    if (_disposed) return;
    final enabled = _prefs.getBool(_kEnabled) ?? false;
    if (!enabled) {
      _state = GoogleDriveSyncState.disconnected;
      notifyListeners();
      return;
    }

    final email = _prefs.getString(_kAccountEmail);
    final name = _prefs.getString(_kAccountName);
    final lastMs = _prefs.getInt(_kLastSyncedAt);
    if (email != null && email.isNotEmpty) {
      _account = GoogleDriveAccount(email: email, displayName: name);
    }
    if (lastMs != null) {
      _lastSyncedAt = DateTime.fromMillisecondsSinceEpoch(lastMs, isUtc: true);
    }
    _state = GoogleDriveSyncState.idle;
    notifyListeners();

    final restored = await _authService.attemptLightweightRestore();
    if (_disposed) return;
    if (restored != null) {
      _account = restored;
      await _persistAccount(restored);
    }
    _startPeriodicTimer();
    unawaited(syncNow(userInitiated: false));
  }

  Future<bool> connect() async {
    if (_disposed) return false;
    _lastError = null;
    final signedIn = await _authService.signIn();
    if (_disposed || signedIn == null) {
      return false;
    }

    _account = signedIn;
    await _prefs.setBool(_kEnabled, true);
    await _persistAccount(signedIn);
    _state = GoogleDriveSyncState.idle;
    _startPeriodicTimer();
    notifyListeners();

    return syncNow(userInitiated: true);
  }

  Future<void> disconnect() async {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _pendingSyncAfterFlight = false;

    await _authService.signOut();
    await Future.wait([
      _prefs.remove(_kEnabled),
      _prefs.remove(_kAccountEmail),
      _prefs.remove(_kAccountName),
      _prefs.remove(_kLastSyncedAt),
      _prefs.remove(_kRemoteFileId),
    ]);

    _account = null;
    _lastSyncedAt = null;
    _lastError = null;
    _state = GoogleDriveSyncState.disconnected;
    notifyListeners();
  }

  Future<bool> syncNow({bool userInitiated = false}) {
    if (_disposed || !isConnected) {
      return Future<bool>.value(false);
    }
    final active = _inFlightSync;
    if (active != null) {
      _pendingSyncAfterFlight = true;
      return active;
    }

    final future = _performSync(userInitiated: userInitiated);
    _inFlightSync = future;
    future.whenComplete(() {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
      }
      if (_pendingSyncAfterFlight && !_disposed && isConnected) {
        _pendingSyncAfterFlight = false;
        unawaited(syncNow(userInitiated: false));
      }
    });
    return future;
  }

  Future<bool> _performSync({required bool userInitiated}) async {
    if (_disposed || !isConnected) return false;

    _debounceTimer?.cancel();
    _debounceTimer = null;
    _state = GoogleDriveSyncState.syncing;
    _lastError = null;
    notifyListeners();

    try {
      await _onBeforeSync?.call();

      var token = await _authService.getAccessToken(interactive: userInitiated);
      if (_disposed) return false;
      if (token == null || token.isEmpty) {
        _state = GoogleDriveSyncState.error;
        _lastError = 'Reconnect Google Drive to grant sync permission.';
        notifyListeners();
        return false;
      }

      RemoteSyncFile? remoteFile;
      try {
        remoteFile = await _remoteStore.fetchSyncFile(token);
      } on GoogleDriveUnauthorizedException {
        await _authService.clearAccessToken(token);
        token = await _authService.getAccessToken(interactive: userInitiated);
        if (token == null || token.isEmpty) {
          rethrow;
        }
        remoteFile = await _remoteStore.fetchSyncFile(token);
      }

      final localPayload = await _backupService.exportSyncPayload(
        deviceId: _deviceId,
      );

      SyncPayload payloadToUpload = localPayload;
      var shouldUpload = false;
      var shouldApplyLocally = false;

      if (remoteFile == null) {
        shouldUpload = true;
      } else {
        await _prefs.setString(_kRemoteFileId, remoteFile.fileId);
        final remotePayload = SyncPayload.fromJsonString(remoteFile.content);
        final merge = SyncMergeEngine.merge(
          localPayload,
          remotePayload,
          now: _nowProvider(),
        );
        payloadToUpload = merge.mergedPayload;
        shouldApplyLocally = merge.localChanged;
        shouldUpload = merge.remoteChanged;
      }

      if (shouldApplyLocally) {
        await _backupService.applySyncPayload(payloadToUpload);
        await _onRemoteApplied?.call();
      }

      if (shouldUpload) {
        final existingId =
            remoteFile?.fileId ?? _prefs.getString(_kRemoteFileId);
        final encoded = payloadToUpload.toJsonString();
        RemoteSyncFile uploaded;
        try {
          uploaded = await _remoteStore.uploadSyncFile(
            token,
            encoded,
            existingFileId: existingId,
          );
        } on GoogleDriveUnauthorizedException {
          await _authService.clearAccessToken(token);
          token = await _authService.getAccessToken(interactive: userInitiated);
          if (token == null || token.isEmpty) {
            rethrow;
          }
          uploaded = await _remoteStore.uploadSyncFile(
            token,
            encoded,
            existingFileId: existingId,
          );
        }
        await _prefs.setString(_kRemoteFileId, uploaded.fileId);
      }

      if (_disposed) return false;
      _lastSyncedAt = _nowProvider().toUtc();
      await _prefs.setInt(
        _kLastSyncedAt,
        _lastSyncedAt!.millisecondsSinceEpoch,
      );
      if (_disposed) return false;
      _state = GoogleDriveSyncState.idle;
      _lastError = null;
      notifyListeners();
      return true;
    } catch (e) {
      if (_disposed) return false;
      _state = GoogleDriveSyncState.error;
      _lastError = _friendlyError(e);
      notifyListeners();
      return false;
    }
  }

  String _friendlyError(Object error) {
    if (error is GoogleDriveConfigException) return error.message;
    if (error is GoogleDriveUnauthorizedException) {
      return 'Google Drive session expired. Tap Sync Now or reconnect.';
    }
    if (error is GoogleDriveNetworkException) {
      return 'Could not reach Google Drive. Check your connection.';
    }
    if (error is FormatException) {
      return 'Remote sync file was malformed: ${error.message}';
    }
    return 'Sync failed. Please try again.';
  }

  Future<void> _persistAccount(GoogleDriveAccount acc) async {
    await Future.wait([
      _prefs.setString(_kAccountEmail, acc.email),
      if (acc.displayName != null && acc.displayName!.isNotEmpty)
        _prefs.setString(_kAccountName, acc.displayName!)
      else
        _prefs.remove(_kAccountName),
    ]);
  }

  void _handleLocalChange() {
    if (_disposed || !isConnected) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceDuration, () {
      if (!_disposed && isConnected) {
        unawaited(syncNow(userInitiated: false));
      }
    });
  }

  void _startPeriodicTimer() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    final interval = _periodicInterval;
    if (interval == null || interval <= Duration.zero) return;
    _periodicTimer = Timer.periodic(interval, (_) {
      if (!_disposed && isConnected) {
        unawaited(syncNow(userInitiated: false));
      }
    });
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _changeTracker.removeListener(_handleLocalChange);
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();
    super.dispose();
  }
}
