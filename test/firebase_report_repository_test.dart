import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
// This test replaces the delegate of the installed FlutterFire SDK.
// ignore: depend_on_referenced_packages
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart'
    as platform;
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_storage/firebase_storage.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_storage_platform_interface/firebase_storage_platform_interface.dart'
    as storage_platform;
import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/report/firebase_report_repository.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/sharing/firebase_work_party_enrollment_repository.dart';
import 'package:reresik/src/sharing/firebase_work_party_listing_repository.dart';
import 'package:reresik/src/sharing/work_party_enrollment.dart';
import 'package:reresik/src/sharing/work_party_invitation.dart';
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
  final queryReads =
      <({String path, Map<String, dynamic> parameters, Source source})>[];
  final queryDocuments = <List<platform.DocumentSnapshotPlatform>>[];
  final updates = <({String path, Map<FieldPath, dynamic> fields})>[];
  final sets = <String, Map<String, dynamic>>{};
  final deletes = <String>[];
  void Function()? afterTransaction;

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
      afterTransaction?.call();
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

class _Storage extends storage_platform.FirebaseStoragePlatform {
  _Storage({required super.appInstance, required super.bucket});

  final objects = <String, Uint8List>{};
  final reads = <({String path, int maxSize})>[];
  final uploads = <String>[];
  bool loseUploadResponse = false;

  @override
  storage_platform.FirebaseStoragePlatform delegateFor({
    required FirebaseApp app,
    required String bucket,
  }) => this;

  @override
  storage_platform.ReferencePlatform ref(String path) => _Photo(this, path);
}

class _Photo extends storage_platform.ReferencePlatform {
  _Photo(this._storage, String path) : super(_storage, path);

  final _Storage _storage;

  @override
  Future<FullMetadata> getMetadata() async {
    final bytes = _storage.objects[fullPath];
    if (bytes == null) {
      throw FirebaseException(
        plugin: 'firebase_storage',
        code: 'object-not-found',
      );
    }
    return _Metadata(bytes.length);
  }

  @override
  Future<Uint8List?> getData(int maxSize) async {
    _storage.reads.add((path: fullPath, maxSize: maxSize));
    return _storage.objects[fullPath];
  }

  @override
  storage_platform.TaskPlatform putData(
    Uint8List data, [
    SettableMetadata? metadata,
  ]) {
    expect(metadata?.contentType, 'image/jpeg');
    expect(_storage.objects, isNot(contains(fullPath)));
    _storage.uploads.add(fullPath);
    _storage.objects[fullPath] = Uint8List.fromList(data);
    return _Upload(_storage.loseUploadResponse);
  }
}

class _Metadata extends FullMetadata {
  _Metadata(int size) : super({'size': size, 'contentType': 'image/jpeg'});
}

class _Upload extends storage_platform.TaskPlatform {
  _Upload(this._loseResponse);

  final bool _loseResponse;

  @override
  storage_platform.TaskSnapshotPlatform get snapshot => _UploadSnapshot();

  @override
  Future<storage_platform.TaskSnapshotPlatform> get onComplete async {
    if (_loseResponse) {
      throw FirebaseException(plugin: 'firebase_storage', code: 'unknown');
    }
    return snapshot;
  }
}

class _UploadSnapshot extends storage_platform.TaskSnapshotPlatform {
  _UploadSnapshot() : super(TaskState.success, {});
}

class _Collection extends platform.CollectionReferencePlatform {
  _Collection(super.firestore, super.path);

  @override
  Map<String, dynamic> get parameters => {'orderBy': <List<dynamic>>[]};

  @override
  platform.DocumentReferencePlatform doc([String? path]) =>
      firestore.doc('${this.path}/$path');

  @override
  platform.QueryPlatform orderBy(Iterable<List<dynamic>> orders) => _Query(
    firestore as _Firestore,
    path,
    {...parameters, 'orderBy': orders.toList()},
  );
}

class _Query extends platform.QueryPlatform {
  _Query(this._fake, this.path, Map<String, dynamic> parameters)
    : super(_fake, parameters);

  final _Firestore _fake;
  final String path;

  @override
  bool get isCollectionGroupQuery => false;

  @override
  platform.QueryPlatform startAfterDocument(
    List<dynamic> orders,
    List<dynamic> values,
  ) => _Query(_fake, path, {
    ...parameters,
    'orderBy': orders,
    'startAfter': values,
  });

  @override
  platform.QueryPlatform limit(int limit) =>
      _Query(_fake, path, {...parameters, 'limit': limit});

  @override
  Future<platform.QuerySnapshotPlatform> get([
    GetOptions options = const GetOptions(),
  ]) async {
    _fake.queryReads.add((
      path: path,
      parameters: parameters,
      source: options.source,
    ));
    return platform.QuerySnapshotPlatform(
      _fake.queryDocuments.removeAt(0),
      [],
      platform.SnapshotMetadataPlatform(false, false),
    );
  }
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
  late _Storage storage;
  late FirebaseReportRepository repository;
  late FirebaseWorkPartyListingRepository listings;
  late FirebaseWorkPartyEnrollmentRepository enrollments;
  var databaseNumber = 0;

  setUpAll(() async => app = await Firebase.initializeApp());
  setUp(() {
    final original = platform.FirebaseFirestorePlatform.instance;
    final originalStorage = storage_platform.FirebaseStoragePlatform.instance;
    addTearDown(() => platform.FirebaseFirestorePlatform.instance = original);
    addTearDown(
      () => storage_platform.FirebaseStoragePlatform.instance = originalStorage,
    );
    firestore = _Firestore(appInstance: app);
    platform.FirebaseFirestorePlatform.instance = firestore;
    final database = FirebaseFirestore.instanceFor(
      app: app,
      databaseId: 'test-${++databaseNumber}',
    );
    final bucket = 'fake-test-bucket-$databaseNumber';
    storage = _Storage(appInstance: app, bucket: bucket);
    storage_platform.FirebaseStoragePlatform.instance = storage;
    repository = FirebaseReportRepository(
      database,
      FirebaseStorage.instanceFor(app: app, bucket: bucket),
    );
    listings = FirebaseWorkPartyListingRepository(database);
    enrollments = FirebaseWorkPartyEnrollmentRepository(database);
  });

  group('Cleanup evidence', () {
    const attemptId = 'AbcdEfgh123456789012';
    const otherAttempt = 'abcdEFGH123456789012';
    const photoPath = 'reports/$_uid/$_id/evidence/$attemptId/after.jpg';
    final draft = CleanupEvidenceDraft(
      attemptId: attemptId,
      photo: ReportPhoto(
        Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
        _scheduledAt,
      ),
      distanceMeters: 50.01,
      accuracyMeters: 11.5,
    );

    Map<String, Object> confirmed(String id) => {
      ..._document(meetingPoint: 'Balai warga'),
      'status': awaitingVerificationStatus,
      'cleanupEvidence': {
        'photoPath': cleanupEvidencePhotoPath(_uid, _id, id),
        'capturedAt': Timestamp.fromDate(_scheduledAt),
        'submittedAt': Timestamp.fromDate(
          _scheduledAt.add(const Duration(minutes: 1)),
        ),
        'distanceMeters': draft.distanceMeters,
        'accuracyMeters': draft.accuracyMeters,
      },
    };

    setUp(() {
      firestore.transactionData = _document(meetingPoint: 'Balai warga');
      firestore.serverData = _document(meetingPoint: 'Balai warga');
    });

    test(
      'Lost upload response reuses identical bytes with one atomic write',
      () async {
        storage.loseUploadResponse = true;
        await expectLater(
          repository.submitCleanupEvidence(_uid, _id, draft),
          throwsA(_failureCode('unknown')),
        );
        expect(firestore.updates, isEmpty);
        firestore.afterTransaction = () =>
            firestore.serverData = confirmed(attemptId);
        final result = await repository.submitCleanupEvidence(_uid, _id, draft);
        expect(storage.uploads, [photoPath]);
        expect(storage.reads, [
          (path: photoPath, maxSize: reportPhotoByteLimit),
        ]);
        expect(firestore.attemptLimits, [1]);
        expect(
          firestore.serverReads,
          everyElement((path: _path, source: Source.server)),
        );
        final fields = firestore.updates.single.fields;
        expect(
          fields.keys,
          unorderedEquals([
            FieldPath(const ['status']),
            FieldPath(const ['cleanupEvidence']),
          ]),
        );
        expect(fields[FieldPath(const ['status'])], awaitingVerificationStatus);
        expect(fields[FieldPath(const ['cleanupEvidence'])], {
          ...(confirmed(attemptId)['cleanupEvidence'] as Map<String, Object>),
          'submittedAt': isA<platform.FieldValuePlatform>(),
        });
        expect(result.conflict, isFalse);
        expect(result.report.cleanupEvidence?.distanceMeters, 50.01);
      },
    );

    test('Same-size different bytes cannot be reused or overwritten', () async {
      storage.objects[photoPath] = Uint8List.fromList([1, 2, 3, 4]);
      await expectLater(
        repository.submitCleanupEvidence(_uid, _id, draft),
        throwsA(isA<ReportFailure>()),
      );
      expect(storage.uploads, isEmpty);
      expect(firestore.attemptLimits, isEmpty);
    });

    test(
      'Retrying the same work party after proof preserves its receipt',
      () async {
        firestore.transactionData = confirmed(attemptId);
        firestore.serverData = confirmed(attemptId);
        final started = await repository.startWorkParty(_uid, _id, _requested);
        final checked = await repository.checkWorkParty(_uid, _id, _requested);
        for (final result in [started, checked!]) {
          expect(result.conflict, isFalse);
          expect(result.report.status, awaitingVerificationStatus);
          expect(result.report.cleanupEvidence?.photoPath, photoPath);
        }
        expect(firestore.updates, isEmpty);
      },
    );

    for (final winner in [attemptId, otherAttempt]) {
      test(
        'Unacknowledged transaction returns confirmed receipt $winner',
        () async {
          firestore.commitErrors.add('permission-denied');
          firestore.afterTransaction = () =>
              firestore.serverData = confirmed(winner);
          final result = await repository.submitCleanupEvidence(
            _uid,
            _id,
            draft,
          );
          expect(result.conflict, winner != attemptId);
          expect(firestore.attemptLimits, [1]);
          expect(firestore.updates, hasLength(1));
          await repository.submitCleanupEvidence(_uid, _id, draft);
          expect(firestore.updates, hasLength(1));
          expect(storage.uploads, [photoPath]);
        },
      );
    }

    for (final pending in [false, true]) {
      test(
        'No confirmed receipt from ${pending ? 'pending' : 'cached'} snapshot',
        () async {
          firestore.commitErrors.add('permission-denied');
          firestore.afterTransaction = () {
            firestore.serverData = confirmed(attemptId);
            if (pending) {
              firestore.pendingPaths.add(_path);
            } else {
              firestore.cachedPaths.add(_path);
            }
          };
          await expectLater(
            repository.submitCleanupEvidence(_uid, _id, draft),
            throwsA(
              allOf(
                isA<ReportFailure>(),
                isNot(isA<CleanupEvidenceRejection>()),
              ),
            ),
          );
          expect(firestore.attemptLimits, [1]);
        },
      );
    }

    test(
      'Denied retry is definitive only after server confirms no receipt',
      () async {
        firestore.commitErrors.addAll(['unavailable', 'permission-denied']);
        await expectLater(
          repository.submitCleanupEvidence(_uid, _id, draft),
          throwsA(_failureCode('unavailable')),
        );
        await expectLater(
          repository.submitCleanupEvidence(_uid, _id, draft),
          throwsA(isA<CleanupEvidenceRejection>()),
        );
        expect(storage.uploads, [photoPath]);
        expect(
          firestore.serverReads,
          List.filled(4, (path: _path, source: Source.server)),
        );
      },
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

  test(
    'private publication reconciles five atomic writes after lost ACK',
    () async {
      const id = 'ABCDEFGHIJKLMNOP1234';
      const summary = 'workPartyInvitationListings/$id';
      final report = _document(meetingPoint: 'Balai warga');
      final action = report['action'] as Map;
      final projection = {
        'scheduledAt': action['scheduledAt'] as Timestamp,
        'timeZone': action['timeZone'] as String,
        'areaCode': 'sleman',
      };
      firestore.transactionData = report;
      firestore.serverData = {
        ...report,
        'listingId': id,
        'invitationOnly': true,
      };
      firestore.serverDocuments[summary] = projection;
      firestore.commitErrors.add('unavailable');

      final result = await listings.publishPrivate(_uid, _id, (
        id: id,
        area: WorkPartyArea.sleman,
      ));

      expect(result.invitationOnly, isTrue);
      expect(result.listing?.id, id);
      expect(firestore.attemptLimits, [1]);
      expect(firestore.updates.single.fields, {
        FieldPath(const ['listingId']): id,
        FieldPath(const ['invitationOnly']): true,
      });
      expect(firestore.sets, {
        summary: projection,
        'workPartyListingLinks/$id': {'reportId': _id},
        'workPartyEnrollments/$id': {'volunteerQuota': 12, 'volunteerCount': 0},
        'workPartyMeetingPoints/$id': {'meetingPoint': 'Balai warga'},
      });
      expect(firestore.serverReads, [
        (path: _path, source: Source.server),
        (path: summary, source: Source.server),
      ]);
    },
  );

  group('Private work party invitations', () {
    const id = 'ABCDEFGHIJKLMNOP1234';
    const recipient = 'aBcDeF0123456789AbCdEfGhIjKl';
    const summaryPath = 'workPartyInvitationListings/$id';
    const inboxPath = 'users/$recipient/workPartyInvitations';
    const invitationPath = '$inboxPath/$id';
    final scheduledAt = Timestamp(1800000000, 123456789);
    final invitedAt = Timestamp(1700000000, 123456000);
    final projection = {
      'scheduledAt': scheduledAt,
      'timeZone': 'WITA',
      'areaCode': 'sleman',
    };
    final invitation = {...projection, 'invitedAt': invitedAt};

    setUp(() {
      final report = {
        ..._document(meetingPoint: 'Balai warga'),
        'listingId': id,
        'invitationOnly': true,
      };
      firestore.transactionData = report;
      firestore.serverData = report;
      firestore.transactionDocuments[summaryPath] = projection;
      firestore.transactionDocuments[invitationPath] = null;
      firestore.serverDocuments[invitationPath] = invitation;
    });

    test(
      'Account code validation trims but preserves case and rejects self',
      () {
        expect(workPartyInvitationRecipient(' $recipient\n', _uid), recipient);
        expect(workPartyInvitationRecipient(recipient, recipient), isNull);
        for (final invalid in [
          '',
          'person@example.com',
          '$recipient/',
          recipient.substring(1),
        ]) {
          expect(workPartyInvitationRecipient(invalid, _uid), isNull);
        }
      },
    );

    test('Lost invite ACK confirms exact invite; retry after withdrawal does not write', () async {
      firestore.commitErrors.add('unavailable');
      await listings.sendInvitation(_uid, _id, id, ' $recipient ');
      expect(firestore.transactionReads, [_path, invitationPath, summaryPath]);
      expect(firestore.sets.keys, [invitationPath]);
      final fields = firestore.sets.values.single;
      expect(fields.keys, [...projection.keys, 'invitedAt']);
      expect(fields['scheduledAt'], scheduledAt);
      expect(fields['invitedAt'], isA<FieldValue>());
      expect(firestore.serverReads, [
        (path: _path, source: Source.server),
        (path: invitationPath, source: Source.server),
      ]);
      firestore.sets.clear();
      firestore.transactionReads.clear();
      firestore.transactionDocuments[summaryPath] = null;
      firestore.transactionDocuments[invitationPath] = invitation;
      await listings.sendInvitation(_uid, _id, id, recipient);
      expect(firestore.transactionReads, [_path, invitationPath]);
      expect(firestore.sets, isEmpty);
      expect(firestore.attemptLimits, [1, 1]);
    });

    test('Invite pending on server read is not confirmed', () async {
      firestore.pendingPaths.add(invitationPath);
      await expectLater(
        listings.sendInvitation(_uid, _id, id, recipient),
        throwsStateError,
      );
    });

    test(
      'Inbox orders by invitedAt, uses cursor and rejects another UID',
      () async {
        String idAt(int index) => index.toString().padLeft(20, 'a');
        final docs = [
          for (var index = 21; index >= 1; index--)
            firestore.snapshot('$inboxPath/${idAt(index)}', invitation),
        ];
        firestore.queryDocuments.addAll([
          docs,
          [docs.last],
        ]);
        final first = await listings.listOwnInvitations(recipient);
        expect(first.invitations, hasLength(20));
        await expectLater(
          listings.listOwnInvitations(_uid, after: first.next),
          throwsArgumentError,
        );
        final second = await listings.listOwnInvitations(
          recipient,
          after: first.next,
        );
        expect(second.invitations.single.listing.id, idAt(1));
        expect(second.next, isNull);
        expect(firestore.queryReads.map((read) => read.path), [
          inboxPath,
          inboxPath,
        ]);
        expect(firestore.queryReads.map((read) => read.source), [
          Source.server,
          Source.server,
        ]);
        expect(firestore.queryReads.first.parameters['limit'], 21);
        expect(firestore.queryReads.first.parameters['orderBy'], [
          [
            FieldPath(const ['invitedAt']),
            true,
          ],
        ]);
        expect(firestore.queryReads.last.parameters['startAfter'], [
          invitedAt,
          idAt(2),
        ]);
      },
    );

    test(
      'Private join reads private summary and reconciles with M10 receipt',
      () async {
        const quotaPath = 'workPartyEnrollments/$id';
        const receiptPath = 'users/$recipient/workPartyRegistrations/$id';
        firestore.transactionDocuments[quotaPath] = {
          'volunteerQuota': 1,
          'volunteerCount': 0,
        };
        firestore.transactionDocuments[receiptPath] = null;
        firestore.serverDocuments[receiptPath] = {
          ...projection,
          'joinedAt': invitedAt,
        };
        firestore.commitErrors.add('unavailable');

        final receipt = await enrollments.joinPrivate(recipient, id);

        expect(receipt.listing.id, id);
        expect(firestore.attemptLimits, [1]);
        expect(firestore.transactionReads, [
          receiptPath,
          summaryPath,
          quotaPath,
        ]);
        expect(firestore.updates.single.fields, {
          FieldPath(const ['volunteerCount']): 1,
        });
        expect(firestore.sets[receiptPath]?['scheduledAt'], scheduledAt);
        expect(firestore.serverReads, [
          (path: receiptPath, source: Source.server),
        ]);
      },
    );
  });

  group('Work party enrollment', () {
    const id = 'ABCDEFGHIJKLMNOP1234';
    const listingPath = 'workPartyListings/$id';
    const quotaPath = 'workPartyEnrollments/$id';
    const pointPath = 'workPartyMeetingPoints/$id';
    const receiptPath = 'users/$_uid/workPartyRegistrations/$id';
    final at = Timestamp(1800000000, 123456789);
    final projection = {
      'scheduledAt': at,
      'timeZone': 'WITA',
      'areaCode': 'sleman',
    };
    final receipt = {
      ...projection,
      'joinedAt': Timestamp(1700000000, 123456000),
    };
    const quota = {'volunteerQuota': 12, 'volunteerCount': 0};
    const full = {'volunteerQuota': 12, 'volunteerCount': 12};

    setUp(() {
      firestore.transactionDocuments.addAll({
        _path: {..._document(meetingPoint: 'Balai warga'), 'listingId': id},
        listingPath: projection,
        quotaPath: quota,
        receiptPath: null,
      });
      firestore.serverDocuments.addAll({
        listingPath: projection,
        quotaPath: quota,
        receiptPath: receipt,
      });
    });

    test(
      'Activation confirms a lost ACK with no private link or point read',
      () async {
        firestore.transactionDocuments[quotaPath] = null;
        firestore.commitErrors.add('unavailable');

        final result = await enrollments.activate(_uid, _id, id);

        expect((result.quota, result.count), (12, 0));
        expect(firestore.attemptLimits, [1]);
        expect(firestore.transactionReads, [_path, listingPath, quotaPath]);
        expect(firestore.sets, {
          quotaPath: quota,
          pointPath: {'meetingPoint': 'Balai warga'},
        });
        expect(firestore.updates, isEmpty);
        expect(firestore.serverReads, [
          (path: listingPath, source: Source.server),
          (path: quotaPath, source: Source.server),
        ]);
      },
    );

    test(
      'Activation retries existing enrollment without resetting count',
      () async {
        firestore.transactionDocuments[quotaPath] = full;
        firestore.serverDocuments[quotaPath] = full;

        expect((await enrollments.activate(_uid, _id, id)).isFull, isTrue);
        expect(firestore.sets, isEmpty);
        expect(firestore.updates, isEmpty);
      },
    );

    test(
      'Public enrollment cannot confirm activation for a mismatched owner',
      () async {
        await expectLater(
          enrollments.activate('another', _id, id),
          throwsA(WorkPartyEnrollmentFailure.rejected),
        );
        expect(firestore.transactionReads, [_path]);
        expect(firestore.serverReads, isEmpty);
        expect(firestore.sets, isEmpty);
      },
    );

    test('Active legacy quota absence must be server-confirmed', () async {
      firestore.serverDocuments[quotaPath] = null;
      expect(await enrollments.getEnrollment(id), isNull);
      firestore.pendingPaths.add(quotaPath);
      await expectLater(
        enrollments.getEnrollment(id),
        throwsA(WorkPartyEnrollmentFailure.unconfirmed),
      );
      firestore.pendingPaths.clear();
      firestore.cachedPaths.add(quotaPath);
      await expectLater(
        enrollments.getEnrollment(id),
        throwsA(WorkPartyEnrollmentFailure.unconfirmed),
      );
      firestore.cachedPaths.clear();
      firestore.serverDocuments[listingPath] = null;
      firestore.serverErrors[quotaPath] = 'permission-denied';
      await expectLater(
        enrollments.getEnrollment(id),
        throwsA(WorkPartyEnrollmentFailure.unavailable),
      );
    });

    test('Join uses exact raw timestamp, one increment and one attempt after lost ACK', () async {
      firestore.commitErrors.addAll(['unavailable', 'permission-denied']);

      final result = await enrollments.join(_uid, id);

      expect(result.listing.area, WorkPartyArea.sleman);
      expect(firestore.attemptLimits, [1]);
      expect(firestore.transactionReads, [receiptPath, listingPath, quotaPath]);
      final update = firestore.updates.single;
      expect(update.path, quotaPath);
      expect(update.fields, {
        FieldPath(const ['volunteerCount']): 1,
      });
      expect(firestore.sets.keys, [receiptPath]);
      final written = firestore.sets[receiptPath]!;
      expect(written.keys, receipt.keys);
      expect(identical(written['scheduledAt'], at), isTrue);
      expect(written['timeZone'], 'WITA');
      expect(written['areaCode'], 'sleman');
      expect(written['joinedAt'], isA<FieldValue>());
      expect(firestore.serverReads, [
        (path: receiptPath, source: Source.server),
      ]);
    });

    test(
      'Retry after withdrawal checks owned receipt without writing a duplicate',
      () async {
        firestore.transactionDocuments[receiptPath] = receipt;
        firestore.transactionDocuments[listingPath] = null;
        firestore.serverDocuments[listingPath] = null;

        expect((await enrollments.join(_uid, id)).listing.id, id);
        expect(firestore.transactionReads, [receiptPath]);
        expect(firestore.updates, isEmpty);
        expect(firestore.sets, isEmpty);
      },
    );

    test('Unknown outcome stays unknown with pending receipt or no proof of commit', () async {
      firestore.commitErrors.add('unavailable');
      firestore.pendingPaths.add(receiptPath);
      await expectLater(
        enrollments.join(_uid, id),
        throwsA(WorkPartyEnrollmentFailure.unconfirmed),
      );
      firestore.pendingPaths.clear();
      firestore.serverDocuments[receiptPath] = null;
      firestore.commitErrors.add('aborted');
      await expectLater(
        enrollments.join(_uid, id),
        throwsA(WorkPartyEnrollmentFailure.unconfirmed),
      );
      expect(firestore.attemptLimits, [1, 1]);
      expect(firestore.sets.keys, [receiptPath]);
    });

    test(
      'Server confirms last seat lost or listing withdrawn after a conflict',
      () async {
        firestore.serverDocuments[receiptPath] = null;
        firestore.serverDocuments[quotaPath] = full;
        firestore.commitErrors.add('aborted');
        await expectLater(
          enrollments.join(_uid, id),
          throwsA(WorkPartyEnrollmentFailure.full),
        );
        firestore.serverDocuments[listingPath] = null;
        firestore.commitErrors.add('permission-denied');
        await expectLater(
          enrollments.join(_uid, id),
          throwsA(WorkPartyEnrollmentFailure.unavailable),
        );
        expect(firestore.attemptLimits, [1, 1]);
        expect(
          firestore.serverReads.every((read) => read.source == Source.server),
          isTrue,
        );
      },
    );

    test(
      'Own pages use 21 ordered results and cursor survives equal timestamps',
      () async {
        const path = 'users/$_uid/workPartyRegistrations';
        String idAt(int index) => index.toString().padLeft(20, 'a');
        final docs = [
          for (var index = 21; index >= 1; index--)
            firestore.snapshot('$path/${idAt(index)}', receipt),
        ];
        firestore.queryDocuments.addAll([
          docs,
          [docs.last],
        ]);

        final first = await enrollments.listOwnRegistrations(_uid);
        expect(first.registrations, hasLength(20));
        expect(first.registrations.last.listing.id, idAt(2));
        expect(first.next, isNotNull);
        await expectLater(
          enrollments.listOwnRegistrations('another', after: first.next),
          throwsArgumentError,
        );
        final second = await enrollments.listOwnRegistrations(
          _uid,
          after: first.next,
        );
        expect(second.registrations.single.listing.id, idAt(1));
        expect(second.next, isNull);
        expect(firestore.queryReads.map((read) => read.path), [path, path]);
        expect(firestore.queryReads.map((read) => read.source), [
          Source.server,
          Source.server,
        ]);
        expect(firestore.queryReads.map((read) => read.parameters['limit']), [
          21,
          21,
        ]);
        expect(firestore.queryReads.first.parameters['orderBy'], [
          [
            FieldPath(const ['scheduledAt']),
            true,
          ],
        ]);
        expect(firestore.queryReads.last.parameters['startAfter'], [
          at,
          idAt(2),
        ]);
        expect(firestore.serverReads, isEmpty);
      },
    );
  });
}
