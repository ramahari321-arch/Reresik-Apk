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
import 'package:reresik/src/sharing/firebase_work_party_listing_repository.dart';
import 'package:reresik/src/sharing/work_party_listing.dart';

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
  final transactionDocuments = <String, Map<String, Object>?>{};
  final serverDocuments = <String, Map<String, Object>?>{};
  final cachedPaths = <String>{};
  final pendingPaths = <String>{};
  final serverErrors = <String, String>{};
  bool pendingWrites = false;
  final commitErrors = <String>[];
  final attemptLimits = <int>[];
  final transactionReads = <String>[];
  final serverReads = <({String path, Source source})>[];
  final updates = <({String path, Map<FieldPath, dynamic> fields})>[];
  final sets = <String, Map<String, dynamic>>{};
  final deletes = <String>[];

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
    Map<String, Object>? data, {
    bool hasPendingWrites = false,
  }) => platform.DocumentSnapshotPlatform(
    this,
    path,
    data,
    platform.InternalSnapshotMetadata(
      hasPendingWrites: hasPendingWrites,
      isFromCache: cachedPaths.contains(path),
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
    if (_fake.serverErrors[path] case final code?) {
      throw FirebaseException(plugin: 'cloud_firestore', code: code);
    }
    return _fake.snapshot(
      path,
      _fake.serverDocuments.containsKey(path)
          ? _fake.serverDocuments[path]
          : _fake.serverData,
      hasPendingWrites:
          _fake.pendingWrites || _fake.pendingPaths.contains(path),
    );
  }
}

class _Transaction extends platform.TransactionPlatform {
  _Transaction(this._fake);

  final _Firestore _fake;

  @override
  Future<platform.DocumentSnapshotPlatform> get(String documentPath) async {
    _fake.transactionReads.add(documentPath);
    return _fake.snapshot(
      documentPath,
      _fake.transactionDocuments.containsKey(documentPath)
          ? _fake.transactionDocuments[documentPath]
          : _fake.transactionData,
    );
  }

  @override
  platform.TransactionPlatform update(
    String documentPath,
    Map<FieldPath, dynamic> data,
  ) {
    _fake.updates.add((path: documentPath, fields: data));
    return this;
  }

  @override
  platform.TransactionPlatform set(
    String documentPath,
    Map<String, dynamic> data, [
    SetOptions? options,
  ]) {
    _fake.sets[documentPath] = data;
    return this;
  }

  @override
  platform.TransactionPlatform delete(String documentPath) {
    _fake.deletes.add(documentPath);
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
  late FirebaseWorkPartyListingRepository listings;
  var databaseNumber = 0;

  setUpAll(() async => app = await Firebase.initializeApp());
  setUp(() {
    final original = platform.FirebaseFirestorePlatform.instance;
    addTearDown(() => platform.FirebaseFirestorePlatform.instance = original);
    firestore = _Firestore(appInstance: app);
    platform.FirebaseFirestorePlatform.instance = firestore;
    final database = FirebaseFirestore.instanceFor(
      app: app,
      databaseId: 'test-${++databaseNumber}',
    );
    repository = FirebaseReportRepository(
      database,
      FirebaseStorage.instanceFor(app: app, bucket: 'fake-test-bucket'),
    );
    listings = FirebaseWorkPartyListingRepository(database);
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

  group('Work party sharing', () {
    const listingId = 'AbcdEfgh123456789012';
    const competingId = 'abcdEFGH123456789012';
    const listingPath = 'workPartyListings/$listingId';
    const competingPath = 'workPartyListings/$competingId';
    const linkPath = 'workPartyListingLinks/$listingId';
    const candidate = (id: listingId, area: WorkPartyArea.sleman);
    final canonicalTime = Timestamp(1800000000, 123456789);
    final projection = {
      'scheduledAt': canonicalTime,
      'timeZone': 'WITA',
      'areaCode': 'sleman',
    };

    Map<String, Object> report({String? pointer}) {
      final fields = _document(meetingPoint: 'Balai warga');
      return {
        ...fields,
        'action': {
          ...fields['action'] as Map<String, Object>,
          'scheduledAt': canonicalTime,
        },
        'listingId': ?pointer,
      };
    }

    setUp(() {
      firestore.transactionData = report();
      firestore.serverData = report();
    });

    test('lost publish ACK confirms three atomic writes via server without reading the private link', () async {
      firestore.commitErrors.add('unavailable');
      firestore.serverData = report(pointer: listingId);
      firestore.serverDocuments[listingPath] = projection;

      final result = await listings.publish(_uid, _id, candidate);

      expect(result.id, listingId);
      expect(result.listing?.area, WorkPartyArea.sleman);
      expect(firestore.attemptLimits, [1]);
      expect(firestore.transactionReads, [_path]);
      final update = firestore.updates.single;
      expect(update.path, _path);
      expect(update.fields, {
        FieldPath(const ['listingId']): listingId,
      });
      expect(firestore.sets, {
        linkPath: {'reportId': _id},
        listingPath: projection,
      });
      expect(firestore.serverReads, [
        (path: _path, source: Source.server),
        (path: listingPath, source: Source.server),
      ]);
    });

    test('competing publication wins without writes or substitution', () async {
      firestore.transactionData = report(pointer: competingId);
      firestore.serverData = report(pointer: competingId);
      firestore.serverDocuments[competingPath] = {
        ...projection,
        'areaCode': 'bantul',
      };

      final result = await listings.publish(_uid, _id, candidate);

      expect(result.id, competingId);
      expect(result.listing?.area, WorkPartyArea.bantul);
      expect(firestore.updates, isEmpty);
      expect(firestore.sets, isEmpty);
    });

    test(
      'withdrawal confirms server absence and keeps both tombstones',
      () async {
        firestore.transactionData = report(pointer: listingId);
        firestore.transactionDocuments[listingPath] = projection;
        firestore.serverData = report(pointer: listingId);
        firestore.serverDocuments[listingPath] = null;
        firestore.commitErrors.add('unavailable');

        await listings.withdraw(_uid, _id, listingId);
        final result = await listings.publish(_uid, _id, candidate);

        expect(result.id, listingId);
        expect(result.listing, isNull);
        expect(firestore.attemptLimits, [1, 1]);
        expect(firestore.deletes, [listingPath]);
        expect(firestore.updates, isEmpty);
        expect(firestore.sets, isEmpty);
      },
    );

    test(
      'cached or pending absence and server errors are not withdrawal success',
      () async {
        firestore.transactionData = report(pointer: listingId);
        firestore.transactionDocuments[listingPath] = null;
        firestore.serverData = report(pointer: listingId);
        firestore.serverDocuments[listingPath] = null;

        firestore.cachedPaths.add(listingPath);
        await expectLater(
          listings.withdraw(_uid, _id, listingId),
          throwsStateError,
        );
        firestore.cachedPaths.clear();
        firestore.pendingPaths.add(listingPath);
        await expectLater(listings.get(listingId), throwsStateError);
        firestore.pendingPaths.clear();
        firestore.serverErrors[listingPath] = 'unavailable';
        await expectLater(
          listings.get(listingId),
          throwsA(_failureCode('unavailable')),
        );
        firestore.serverErrors.clear();
        expect(await listings.get(listingId), isNull);
      },
    );
  });
}
