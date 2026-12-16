import 'package:cloud_firestore/cloud_firestore.dart';
// This test replaces the delegate of the installed FlutterFire SDK.
// ignore: depend_on_referenced_packages
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart'
    as platform;
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/report/firebase_report_repository.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';

const _uid = 'member';
const _id = '${_uid}_01234567890123456789';
const _path = 'reports/$_id';

final _scheduledAt = DateTime.utc(2027, 2, 1, 2, 30);
final _requested = WorkPartyAction(
  scheduledAt: _scheduledAt,
  timeZone: WorkPartyTimeZone.wita,
  meetingPoint: '  Balai warga  ',
  volunteerQuota: 12,
);

Map<String, Object> _document({String? meetingPoint}) => {
  'uid': _uid,
  'photoPath': 'reports/$_uid/$_id/before.jpg',
  'latitude': -7.12,
  'longitude': 112.12,
  'accuracy': 12.5,
  'category': 'Plastik',
  'volume': 'Kecil',
  'description': 'Botol plastik',
  'capturedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 15)),
  'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 16)),
  'status': meetingPoint == null ? reportedStatus : actionInProgressStatus,
  if (meetingPoint != null)
    'action': {
      'kind': 'kerja_bakti',
      'scheduledAt': Timestamp.fromDate(_scheduledAt),
      'timeZone': 'WITA',
      'meetingPoint': meetingPoint,
      'volunteerQuota': 12,
    },
};

class _Firestore extends platform.FirebaseFirestorePlatform {
  _Firestore({required super.appInstance});

  Map<String, Object> transactionData = _document();
  Map<String, Object> serverData = _document();
  bool pendingWrites = false;
  final commitErrors = <String>[];
  final attemptLimits = <int>[];
  final transactionReads = <String>[];
  final serverReads = <({String path, Source source})>[];
  final updates = <({String path, Map<FieldPath, dynamic> fields})>[];

  @override
  platform.FirebaseFirestorePlatform delegateFor({
    required FirebaseApp app,
    required String databaseId,
  }) => this;

  @override
  platform.CollectionReferencePlatform collection(String collectionPath) =>
      _Collection(this, collectionPath);

  @override
  platform.DocumentReferencePlatform doc(String documentPath) =>
      _Document(this, documentPath);

  @override
  Future<T?> runTransaction<T>(
    platform.TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    attemptLimits.add(maxAttempts);
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final result = await transactionHandler(_Transaction(this));
      if (commitErrors.isEmpty) return result;
      final code = commitErrors.removeAt(0);
      if (attempt == maxAttempts ||
          code == 'permission-denied' ||
          code == 'invalid-argument') {
        throw FirebaseException(plugin: 'cloud_firestore', code: code);
      }
    }
    throw StateError('Expected at least one transaction attempt');
  }

  platform.DocumentSnapshotPlatform snapshot(
    String path,
    Map<String, Object> data, {
    bool hasPendingWrites = false,
  }) => platform.DocumentSnapshotPlatform(
    this,
    path,
    data,
    platform.InternalSnapshotMetadata(
      hasPendingWrites: hasPendingWrites,
      isFromCache: false,
    ),
  );
}

class _Collection extends platform.CollectionReferencePlatform {
  _Collection(super.firestore, super.path);

  @override
  platform.DocumentReferencePlatform doc([String? path]) =>
      firestore.doc('${this.path}/$path');
}

class _Document extends platform.DocumentReferencePlatform {
  _Document(this._fake, String path) : super(_fake, path);

  final _Firestore _fake;

  @override
  Future<platform.DocumentSnapshotPlatform> get([
    GetOptions options = const GetOptions(),
  ]) async {
    _fake.serverReads.add((path: path, source: options.source));
    return _fake.snapshot(
      path,
      _fake.serverData,
      hasPendingWrites: _fake.pendingWrites,
    );
  }
}

class _Transaction extends platform.TransactionPlatform {
  _Transaction(this._fake);

  final _Firestore _fake;

  @override
  Future<platform.DocumentSnapshotPlatform> get(String documentPath) async {
    _fake.transactionReads.add(documentPath);
    return _fake.snapshot(documentPath, _fake.transactionData);
  }

  @override
  platform.TransactionPlatform update(
    String documentPath,
    Map<FieldPath, dynamic> data,
  ) {
    _fake.updates.add((path: documentPath, fields: data));
    return this;
  }
}

Matcher _failureCode(String code) =>
    isA<FirebaseException>().having((error) => error.code, 'code', code);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  late FirebaseApp app;
  late _Firestore firestore;
  late FirebaseReportRepository repository;
  var databaseNumber = 0;

  setUpAll(() async => app = await Firebase.initializeApp());
  setUp(() {
    final original = platform.FirebaseFirestorePlatform.instance;
    addTearDown(() => platform.FirebaseFirestorePlatform.instance = original);
    firestore = _Firestore(appInstance: app);
    platform.FirebaseFirestorePlatform.instance = firestore;
    repository = FirebaseReportRepository(
      FirebaseFirestore.instanceFor(
        app: app,
        databaseId: 'test-${++databaseNumber}',
      ),
      FirebaseStorage.instanceFor(app: app, bucket: 'fake-test-bucket'),
    );
  });

  test(
    'SDK gets one attempt so later denial cannot mask aborted commit',
    () async {
      firestore.commitErrors.addAll(['aborted', 'permission-denied']);
      Object? failure;
      try {
        await repository.startWorkParty(_uid, _id, _requested);
      } catch (error) {
        failure = error;
      }

      expect(firestore.attemptLimits, [1]);
      expect(firestore.transactionReads, [_path]);
      final update = firestore.updates.single;
      expect(update.path, _path);
      expect(update.fields, {
        FieldPath(const ['status']): actionInProgressStatus,
        FieldPath(const ['action']): _document(
          meetingPoint: 'Balai warga',
        )['action'],
      });
      expect(firestore.commitErrors, ['permission-denied']);
      expect(firestore.serverReads, [(path: _path, source: Source.server)]);
      expect(failure, _failureCode('aborted'));
    },
  );

  test(
    'failed-precondition with no confirmed action stays uncertain',
    () async {
      firestore.commitErrors.add('failed-precondition');

      await expectLater(
        repository.startWorkParty(_uid, _id, _requested),
        throwsA(_failureCode('failed-precondition')),
      );
      expect(firestore.serverReads, [(path: _path, source: Source.server)]);
    },
  );

  for (final (meetingPoint, conflict) in [
    ('Balai warga', false),
    ('Lapangan', true),
  ]) {
    test(
      'failed-precondition reconciles server action (conflict: $conflict)',
      () async {
        firestore.commitErrors.add('failed-precondition');
        firestore.serverData = _document(meetingPoint: meetingPoint);

        final result = await repository.startWorkParty(_uid, _id, _requested);

        expect(result.conflict, conflict);
        expect(result.report.status, actionInProgressStatus);
        expect(result.report.action?.meetingPoint, meetingPoint);
        expect(firestore.updates, hasLength(1));
        expect(firestore.serverReads, [(path: _path, source: Source.server)]);
      },
    );

    test(
      'existing action is returned without a write (conflict: $conflict)',
      () async {
        firestore.transactionData = _document(meetingPoint: meetingPoint);

        final result = await repository.startWorkParty(_uid, _id, _requested);

        expect(result.conflict, conflict);
        expect(result.report.action?.meetingPoint, meetingPoint);
        expect(firestore.transactionReads, [_path]);
        expect(firestore.updates, isEmpty);
        expect(firestore.serverReads, isEmpty);
      },
    );
  }

  for (final code in ['permission-denied', 'invalid-argument']) {
    test('$code is definite only if server read is confirmed', () async {
      firestore.commitErrors.add(code);

      await expectLater(
        repository.startWorkParty(_uid, _id, _requested),
        throwsA(isA<WorkPartyRejection>()),
      );
      expect(firestore.serverReads, [(path: _path, source: Source.server)]);

      firestore.commitErrors.add(code);
      firestore.pendingWrites = true;
      firestore.serverData = _document(meetingPoint: 'Balai warga');
      await expectLater(
        repository.startWorkParty(_uid, _id, _requested),
        throwsA(allOf(isA<ReportFailure>(), isNot(isA<WorkPartyRejection>()))),
      );
      expect(
        firestore.serverReads,
        List.filled(2, (path: _path, source: Source.server)),
      );
    });
  }
}
