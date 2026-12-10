import 'package:balsm_api/balsm_api.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../network/api_providers.dart';
import '../update/maintenance_notice.dart';

/// The single synthetic identity every e2e run uses. Fixed values so assertions
/// can name them.
///
/// Carries NO health data: the flows under test stop at the home shell, so none
/// is needed, and inventing plausible-looking PHI is exactly what the repo's
/// agent rules forbid.
class E2eFixture {
  const E2eFixture._();

  static const userId = '00000000-0000-0000-0000-000000000001';
  static const email = 'e2e@balsm.test';
  static const countryCode = 'EG';
  static const language = 'en';
  static const displayName = 'E2E Tester';
  static const handle = 'e2e_tester';
  static const accessToken = 'e2e-access-token';
  static const refreshToken = 'e2e-refresh-token';
}

/// In-memory [AuthApi]. The public fields are the knobs a test flips to reach a
/// branch the server would normally decide — there is no server here to make
/// one happen.
class FakeAuthApi implements AuthApi {
  /// Every session-issuing call throws `account_locked` with a 90s Retry-After.
  bool lockedOut = false;

  /// The next session-issuing call throws a generic `unauthorized`, then clears
  /// itself — so a test can assert both that the error shows AND that a retry
  /// recovers, rather than latching into an error state.
  bool failNextSignIn = false;

  /// The next session reports a brand-new account, which routes the UI to
  /// profile setup and its fail-closed age gate.
  bool nextIsNewUser = false;

  AuthTokensResponse _session() {
    if (lockedOut) {
      throw const ApiException(code: 'account_locked', statusCode: 423, retryAfterSeconds: 90);
    }
    if (failNextSignIn) {
      failNextSignIn = false;
      throw const ApiException(code: 'unauthorized', statusCode: 401);
    }
    return AuthTokensResponse(
      accessToken: E2eFixture.accessToken,
      refreshToken: E2eFixture.refreshToken,
      userId: E2eFixture.userId,
      isNewUser: nextIsNewUser,
    );
  }

  @override
  Future<void> requestOtp(RequestOtpRequest request, {CancelToken? cancelToken}) async {}

  @override
  Future<AuthTokensResponse> verifyOtp(VerifyOtpRequest request, {CancelToken? cancelToken}) async => _session();

  @override
  Future<AuthTokensResponse> verifyLink(VerifyLinkRequest request, {CancelToken? cancelToken}) async => _session();

  /// The next Apple/Google sign-in answers 409 `AccountLinkRequired` with this
  /// `link` body (snake_case, as the server sends it), then clears itself.
  Map<String, dynamic>? nextLinkRequired;

  /// The social link calls made, by endpoint (`code`, `verify`, `separate`).
  final List<String> socialLinkCalls = [];

  /// Every Apple/Google and link request sent, in order, as the DTOs the app
  /// built — so a test can check what went on the wire (e.g. `time_zone`).
  final List<Object> socialRequests = [];

  /// The next Apple/Google sign-in answers 200 with `linked_existing: true`
  /// (the Gmail / Workspace shortcut), then clears itself.
  bool nextLinkedExisting = false;

  /// Refusals for the next link-code / verify / separate calls, consumed in
  /// order; an empty list answers with success. Build them as the transport
  /// does, e.g. `ApiException(code: 'InvalidCode', statusCode: 401,
  /// details: {'code': 'InvalidCode', 'attempts_left': 2})`.
  final List<ApiException> linkCodeFailures = [];
  final List<ApiException> linkVerifyFailures = [];
  final List<ApiException> linkSeparateFailures = [];

  AuthTokensResponse _socialSession() {
    if (nextLinkRequired case final link?) {
      nextLinkRequired = null;
      throw ApiException(
        code: 'AccountLinkRequired',
        statusCode: 409,
        details: {'code': 'AccountLinkRequired', 'link': link},
      );
    }
    final session = _session();
    if (!nextLinkedExisting) return session;
    nextLinkedExisting = false;
    return AuthTokensResponse(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
      userId: session.userId,
      linkedExisting: true,
    );
  }

  static void _failNext(List<ApiException> failures) {
    if (failures.isNotEmpty) throw failures.removeAt(0);
  }

  @override
  Future<AuthTokensResponse> signInWithGoogle(GoogleSignInRequest request, {CancelToken? cancelToken}) async {
    socialRequests.add(request);
    return _socialSession();
  }

  @override
  Future<AuthTokensResponse> signInWithApple(AppleSignInRequest request, {CancelToken? cancelToken}) async {
    socialRequests.add(request);
    return _socialSession();
  }

  @override
  Future<SocialLinkCodeResponse> sendSocialLinkCode(
    SocialLinkCodeRequest request, {
    CancelToken? cancelToken,
  }) async {
    socialLinkCalls.add('code');
    socialRequests.add(request);
    _failNext(linkCodeFailures);
    return const SocialLinkCodeResponse(expiresInSeconds: 600);
  }

  @override
  Future<AuthTokensResponse> verifySocialLink(SocialLinkVerifyRequest request, {CancelToken? cancelToken}) async {
    socialLinkCalls.add('verify');
    socialRequests.add(request);
    _failNext(linkVerifyFailures);
    return _session();
  }

  @override
  Future<AuthTokensResponse> createSeparateSocialAccount(
    SocialLinkSeparateRequest request, {
    CancelToken? cancelToken,
  }) async {
    socialLinkCalls.add('separate');
    socialRequests.add(request);
    _failNext(linkSeparateFailures);
    final session = _session();
    return AuthTokensResponse(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
      userId: session.userId,
      isNewUser: true,
    );
  }

  @override
  Future<void> signOut({CancelToken? cancelToken}) async {}

  @override
  Future<RefreshedTokensResponse> refresh(RefreshTokenRequest request, {CancelToken? cancelToken}) async =>
      const RefreshedTokensResponse(accessToken: E2eFixture.accessToken, refreshToken: E2eFixture.refreshToken);

  @override
  Future<RefreshedTokensResponse> recoveryClaim(RecoveryClaimRequest request, {CancelToken? cancelToken}) async =>
      const RefreshedTokensResponse(accessToken: E2eFixture.accessToken, refreshToken: E2eFixture.refreshToken);

  @override
  Future<AuthTokensResponse> passwordSignIn(PasswordSignInRequest request, {CancelToken? cancelToken}) async =>
      _session();

  @override
  Future<void> setPassword(SetPasswordRequest request, {CancelToken? cancelToken}) async {}

  @override
  Future<void> resetPassword(ResetPasswordRequest request, {CancelToken? cancelToken}) async {}

  /// What GET /auth/providers answers. Both off by default, as on a server
  /// with `SocialSignIn:Enabled` unset; null answers 404, as a server older
  /// than the route does.
  AuthProvidersResponse? providers = const AuthProvidersResponse(apple: false, google: false);

  @override
  Future<AuthProvidersResponse> getProviders({CancelToken? cancelToken}) async =>
      providers ?? (throw const ApiException(code: 'not_found', statusCode: 404));

  /// The account's sign-in methods; starts with the email identity only.
  final List<AccountIdentity> identities = [
    const AccountIdentity(provider: 'email', email: 'test@example.com', canDisconnect: false),
  ];

  AccountIdentitiesResponse _identities() => AccountIdentitiesResponse(identities: List.of(identities));

  void _link(String provider) {
    identities
      ..removeWhere((i) => i.provider == provider)
      ..add(AccountIdentity(provider: provider, canDisconnect: true));
  }

  @override
  Future<AccountIdentitiesResponse> getIdentities({CancelToken? cancelToken}) async => _identities();

  @override
  Future<AccountIdentitiesResponse> linkGoogle(LinkGoogleIdentityRequest request, {CancelToken? cancelToken}) async {
    _link('google');
    return _identities();
  }

  @override
  Future<AccountIdentitiesResponse> linkApple(LinkAppleIdentityRequest request, {CancelToken? cancelToken}) async {
    _link('apple');
    return _identities();
  }

  @override
  Future<AccountIdentitiesResponse> unlinkIdentity(String provider, {CancelToken? cancelToken}) async {
    identities.removeWhere((i) => i.provider == provider);
    return _identities();
  }

  @override
  Future<EmailIdentityStartResponse> startEmailIdentity(
    StartEmailIdentityRequest request, {
    CancelToken? cancelToken,
  }) async =>
      const EmailIdentityStartResponse(expiresInSeconds: 600);

  @override
  Future<AccountIdentitiesResponse> completeEmailIdentity(
    CompleteEmailIdentityRequest request, {
    CancelToken? cancelToken,
  }) async {
    identities
      ..removeWhere((i) => i.provider == 'email')
      ..insert(0, AccountIdentity(provider: 'email', email: request.email, canDisconnect: true));
    return _identities();
  }
}

/// In-memory [AccountApi] over a single mutable fixture account. Writes are
/// readable back through [getSelf], so a flow that edits the profile sees its
/// own change the way it would against the real server.
class FakeAccountApi implements AccountApi {
  /// Handles this fake reports as taken; everything else is available.
  final taken = <String>{'balsm', 'admin'};

  /// Per-language display names. Null (the default) keeps
  /// [E2eFixture.displayName], so every existing e2e assertion is unaffected.
  /// The docshots build sets these so captures show a real name — and the
  /// right script for the locale being photographed.
  Map<String, String>? displayNameByLanguage;

  /// Per-language given/family names. The home greeting and the avatar
  /// initials read these, not [displayNameByLanguage] — so setting only the
  /// display name left an Arabic capture greeting "Nour" in Latin script with
  /// Latin initials, which is precisely what an Arabic screenshot exists to
  /// disprove.
  Map<String, String>? firstNameByLanguage;
  Map<String, String>? lastNameByLanguage;

  /// The language [getSelf] answers with. Public so a screenshot driver can
  /// flip locale without going through the change-language endpoint.
  String language = E2eFixture.language;

  /// The handle [getSelf] answers with. Public so a screenshot driver can use
  /// a persona handle instead of the fixture default.
  String? handle = E2eFixture.handle;

  /// The remaining profile fields [getSelf] answers with. Null keeps the
  /// endpoint's "not set yet" shape, which is what e2e asserts against; the
  /// docshots build fills them so captures show a completed profile instead of
  /// a screen full of empty rows.
  String? bio;
  String? gender;
  String? nationality;
  String? phone;
  String? dateOfBirth;
  String? nationalId;

  String _countryCode = E2eFixture.countryCode;

  /// Names the fake reports. Public so a screenshot driver can set them
  /// without round-tripping through [updateProfile].
  String? firstName;
  String? lastName;

  @override
  Future<AccountSelfResponse?> getSelf({CancelToken? cancelToken}) async => AccountSelfResponse(
        id: E2eFixture.userId,
        handle: handle,
        firstName: firstNameByLanguage?[language] ?? firstName,
        lastName: lastNameByLanguage?[language] ?? lastName,
        displayName: displayNameByLanguage?[language] ?? E2eFixture.displayName,
        bio: bio,
        gender: gender,
        nationality: nationality,
        phone: phone,
        countryCode: _countryCode,
        preferredLanguage: language,
        dateOfBirth: dateOfBirth,
        nationalId: nationalId,
      );

  @override
  Future<ClaimHandleResponse> claimHandle(ClaimHandleRequest request, {CancelToken? cancelToken}) async {
    handle = request.handle;
    return ClaimHandleResponse(handle: handle);
  }

  @override
  Future<void> updateProfile(UpdateProfileRequest request, {CancelToken? cancelToken}) async {
    // Null means "leave unchanged" on the real endpoint; mirror that.
    firstName = request.firstName ?? firstName;
    lastName = request.lastName ?? lastName;
    gender = request.gender ?? gender;
    nationality = request.nationality ?? nationality;
    phone = request.phone ?? phone;
    dateOfBirth = request.dateOfBirth ?? dateOfBirth;
    nationalId = request.nationalId ?? nationalId;
  }

  @override
  Future<void> changeLanguage(ChangeLanguageRequest request, {CancelToken? cancelToken}) async {
    language = request.preferredLanguage;
  }

  @override
  Future<void> changeCountry(ChangeCountryRequest request, {CancelToken? cancelToken}) async {
    _countryCode = request.countryCode;
  }

  @override
  Future<HandleAvailabilityResponse> checkHandleAvailability(String handle, {CancelToken? cancelToken}) async =>
      HandleAvailabilityResponse(available: !taken.contains(handle.toLowerCase()));
}

class FakeSessionsApi implements SessionsApi {
  @override
  Future<List<SessionResponse>> listSessions({CancelToken? cancelToken}) async => const [];

  @override
  Future<void> revokeSession(String sessionId, {CancelToken? cancelToken}) async {}

  @override
  Future<RevokeAllSessionsResponse> revokeAllSessions({CancelToken? cancelToken}) async =>
      const RevokeAllSessionsResponse(revokedCount: 0);
}

/// Emergency QR is outside the flows these suites drive. Throwing rather than
/// returning a plausible token keeps an accidental dependency loud instead of
/// letting a test pass against invented data.
class FakeEmergencyQrApi implements EmergencyQrApi {
  @override
  Future<MintQrResponse> mint(MintQrRequest request, {CancelToken? cancelToken}) async =>
      throw const ApiException(code: 'not_implemented', statusCode: 501);

  @override
  Future<ResolveQrResponse> resolve(String tokenId, {CancelToken? cancelToken}) async =>
      throw const ApiException(code: 'not_found', statusCode: 404);

  @override
  Future<ActiveQrResponse?> active({CancelToken? cancelToken}) async => null;

  @override
  Future<void> updateCiphertext(String tokenId, UpdateQrCiphertextRequest request, {CancelToken? cancelToken}) async =>
      throw const ApiException(code: 'not_implemented', statusCode: 501);

  @override
  Future<void> revoke(String tokenId, {CancelToken? cancelToken}) async {}

  @override
  Future<List<QrScanEntry>> scans({CancelToken? cancelToken}) async => const [];
}

/// Account deletion is outside these flows — see [FakeEmergencyQrApi].
class FakeDeletionApi implements DeletionApi {
  static Never _unimplemented() => throw const ApiException(code: 'not_implemented', statusCode: 501);

  @override
  Future<DeletionIntakeResponse> requestIntake({DeletionReauth? reauth, CancelToken? cancelToken}) async =>
      _unimplemented();

  @override
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken}) async => _unimplemented();

  @override
  Future<void> deleteImmediately({DeletionReauth? reauth, CancelToken? cancelToken}) async => _unimplemented();

  /// Nothing pending: the deletion screens open on their first step.
  @override
  Future<DeletionStatusResponse> status({CancelToken? cancelToken}) async =>
      const DeletionStatusResponse(state: 'none');

  @override
  Future<DeletionStatusResponse> resendConfirmation({CancelToken? cancelToken}) async => _unimplemented();

  @override
  Future<DeletionStatusResponse> cancelPending({CancelToken? cancelToken}) async => _unimplemented();

  @override
  Future<DeletionReauthCodeResponse> sendReauthCode({CancelToken? cancelToken}) async => _unimplemented();

  @override
  Future<DeletionLinkConfirmResponse> confirmByLink(String token, {CancelToken? cancelToken}) async => _unimplemented();

  @override
  Future<DeletionStatusResponse> cancelByLink(String token, {CancelToken? cancelToken}) async => _unimplemented();
}

class FakeDisclosureApi implements DisclosureApi {
  /// Disclosure ids this fake was asked to accept, in order.
  final accepted = <String>[];

  @override
  Future<void> accept(AcceptDisclosureRequest request, {CancelToken? cancelToken}) async {
    accepted.add(request.disclosureId);
  }
}

class FakeGeofenceApi implements GeofenceApi {
  /// Empty by default: the fixture country must not be blocked, or every flow
  /// stops at the geofence screen before reaching what it meant to test.
  List<String> deniedCodes = const [];

  @override
  Future<DeniedCountriesResponse> getDeniedCountries({CancelToken? cancelToken}) async =>
      DeniedCountriesResponse(deniedCodes: deniedCodes);
}

/// Care directory with a few fixed places around the fallback map centre
/// (Cairo, 30.0444/31.2357).
///
/// Returning an empty list here left the map tab rendering tiles with no pins,
/// which reads as "the map is broken" and makes the screen impossible to test
/// offline. These are public business listings, not PHI.
class FakeCareDirectoryApi implements CareDirectoryApi {
  /// The directory this fake answers from. Defaults to the e2e fixtures, whose
  /// names are deliberately "E2E …" so a test can never mistake them for real
  /// places. A screenshot driver passes its own set instead — a store listing
  /// cannot show a map pinned with "E2E General Hospital".
  FakeCareDirectoryApi({List<CareEntityResponse>? places}) : places = places ?? _places;

  final List<CareEntityResponse> places;

  static const _places = [
    CareEntityResponse(
      id: 'e2e-hospital-1',
      type: 'hospital',
      nameEn: 'E2E General Hospital',
      nameAr: 'مستشفى الاختبار العام',
      addressEn: '1 Test Street, Cairo',
      addressAr: '١ شارع الاختبار، القاهرة',
      lat: 30.0459,
      lng: 31.2243,
      hours: '24/7',
      phone: '+20 2 0000 0001',
      distanceKm: 1.2,
      rating: 4.5,
    ),
    CareEntityResponse(
      id: 'e2e-pharmacy-1',
      type: 'pharmacy',
      nameEn: 'E2E Pharmacy',
      nameAr: 'صيدلية الاختبار',
      addressEn: '2 Test Street, Cairo',
      addressAr: '٢ شارع الاختبار، القاهرة',
      lat: 30.0402,
      lng: 31.2357,
      hours: '09:00–23:00',
      phone: '+20 2 0000 0002',
      distanceKm: 0.6,
      rating: 4.2,
    ),
    CareEntityResponse(
      id: 'e2e-lab-1',
      type: 'lab',
      nameEn: 'E2E Diagnostics Lab',
      nameAr: 'معمل تحاليل الاختبار',
      addressEn: '3 Test Street, Cairo',
      addressAr: '٣ شارع الاختبار، القاهرة',
      lat: 30.0512,
      lng: 31.2401,
      hours: '08:00–20:00',
      phone: '+20 2 0000 0003',
      distanceKm: 2.1,
      rating: 4,
    ),
    CareEntityResponse(
      id: 'e2e-dentist-1',
      type: 'dentist',
      nameEn: 'E2E Dental Clinic',
      nameAr: 'عيادة الاختبار للأسنان',
      addressEn: '4 Test Street, Cairo',
      addressAr: '٤ شارع الاختبار، القاهرة',
      lat: 30.0480,
      lng: 31.2290,
      hours: '10:00–18:00',
      phone: '+20 2 0000 0004',
      distanceKm: 1.8,
      rating: 4.7,
    ),
  ];

  /// Applies the same narrowing the real endpoint does — radius, single type,
  /// and free text over both scripts — so search can be exercised offline. A
  /// fake that ignored the query would let a broken search look like it works.
  @override
  Future<List<CareEntityResponse>> nearby(NearbyCareQuery query, {CancelToken? cancelToken}) async {
    final text = query.query?.trim().toLowerCase() ?? '';
    return places.where((p) {
      if (query.type != null && p.type != query.type) return false;
      if (query.radiusKm != null && (p.distanceKm ?? 0) > query.radiusKm!) return false;
      if (text.isEmpty) return true;
      return (p.nameEn ?? '').toLowerCase().contains(text) ||
          (p.nameAr ?? '').contains(query.query!.trim()) ||
          (p.addressEn ?? '').toLowerCase().contains(text);
    }).toList(growable: false);
  }

  /// Same narrowing as [nearby], projected to pins — mirroring the real
  /// endpoint, so a map bug cannot hide behind a fake that answers differently.
  @override
  Future<List<CarePinResponse>> pins(CarePinsQuery query, {CancelToken? cancelToken}) async {
    final matched = await nearby(
      NearbyCareQuery(
        lat: query.lat,
        lng: query.lng,
        radiusKm: query.radiusKm,
        type: query.type,
        query: query.query,
      ),
    );
    return matched.map((p) => CarePinResponse(id: p.id, type: p.type, lat: p.lat, lng: p.lng)).toList(growable: false);
  }

  @override
  Future<CareEntityResponse?> byId(String id, {double? lat, double? lng, CancelToken? cancelToken}) async {
    return places.where((p) => p.id == id).firstOrNull;
  }

  @override
  Future<List<MapPackResponse>> packs(MapPacksQuery query, {CancelToken? cancelToken}) async => const [];
}

/// In-memory [FamilyLinksApi] holding one account's view of its links.
///
/// [links] and [cards] are the knobs: seed a row to reach a branch, read them
/// back to assert what the client sent. A jti in [knownJtis] resolves; any
/// other answers `404`, as the server does for unknown, revoked and expired
/// tokens alike. No names or health data are invented here.
class FakeFamilyLinksApi implements FamilyLinksApi {
  /// The caller's links, by id.
  final links = <String, FamilyLinkResponse>{};

  /// Cards the other party sealed for the caller, by link id.
  final cards = <String, SealedCardResponse>{};

  /// Cards the caller sealed for the other party, by link id.
  final sentCards = <String, PutSealedCardRequest>{};

  /// Public keys the caller sent, by link id.
  final sentKeys = <String, String>{};

  /// Profile-QR jtis that resolve to another account.
  final knownJtis = <String>{};

  /// Every call made, as "verb id", in order.
  final calls = <String>[];

  /// When set, every call throws it — e.g. an offline [ApiException].
  ApiException? failWith;

  static const _missing = ApiException(code: 'not_found', statusCode: 404);
  static const _conflict = ApiException(code: 'conflict', statusCode: 409);

  void _guard(String call) {
    calls.add(call);
    if (failWith case final failWith?) throw failWith;
  }

  FamilyLinkResponse _with(FamilyLinkResponse l, {String? status, bool? byMe}) => FamilyLinkResponse(
        id: l.id,
        relation: l.relation,
        status: status ?? l.status,
        direction: l.direction,
        createdAt: l.createdAt,
        updatedAt: l.updatedAt,
        otherAccountId: l.otherAccountId,
        otherDisplayName: l.otherDisplayName,
        otherHandle: l.otherHandle,
        otherPublicKey: l.otherPublicKey,
        cardSharedByMe: byMe ?? l.cardSharedByMe,
        cardSharedWithMe: cards.containsKey(l.id),
      );

  @override
  Future<void> create(CreateFamilyLinkRequest request, {CancelToken? cancelToken}) async {
    _guard('create ${request.id}');
    if (links.containsKey(request.id)) return;
    if (!knownJtis.contains(request.jti)) throw _missing;
    sentKeys[request.id] = request.publicKey;
    links[request.id] = FamilyLinkResponse(
      id: request.id,
      relation: request.relation,
      status: 'pending',
      direction: 'outgoing',
      createdAt: DateTime.utc(2026),
    );
  }

  @override
  Future<List<FamilyLinkResponse>> incoming({String? status, CancelToken? cancelToken}) async {
    _guard('incoming');
    return links.values
        .where((l) => l.direction == 'incoming' && (status == null || l.status == status))
        .map(_with)
        .toList();
  }

  @override
  Future<List<FamilyLinkResponse>> outgoing({CancelToken? cancelToken}) async {
    _guard('outgoing');
    return links.values.where((l) => l.direction == 'outgoing').map(_with).toList();
  }

  @override
  Future<FamilyLinkResponse> get(String id, {CancelToken? cancelToken}) async {
    _guard('get $id');
    final l = links[id];
    if (l == null) throw _missing;
    return _with(l);
  }

  @override
  Future<void> approve(String id, FamilyLinkKeyRequest request, {CancelToken? cancelToken}) async {
    _guard('approve $id');
    final l = links[id];
    if (l == null || l.direction != 'incoming') throw _missing;
    if (l.status != 'pending') throw _conflict;
    sentKeys[id] = request.publicKey;
    links[id] = _with(l, status: 'linked');
  }

  @override
  Future<void> decline(String id, {CancelToken? cancelToken}) async {
    _guard('decline $id');
    final l = links[id];
    if (l == null || l.direction != 'incoming') throw _missing;
    if (l.status != 'pending') throw _conflict;
    links[id] = _with(l, status: 'declined');
  }

  @override
  Future<void> delete(String id, {CancelToken? cancelToken}) async {
    _guard('delete $id');
    final l = links[id];
    if (l == null) return;
    if (l.status == 'pending' && l.direction == 'outgoing') {
      links[id] = _with(l, status: 'cancelled', byMe: false);
    } else if (l.status == 'linked') {
      links[id] = _with(l, status: 'unlinked', byMe: false);
    }
    sentCards.remove(id);
    cards.remove(id);
  }

  @override
  Future<void> putKeys(String id, FamilyLinkKeyRequest request, {CancelToken? cancelToken}) async {
    _guard('putKeys $id');
    if (!links.containsKey(id)) throw _missing;
    sentKeys[id] = request.publicKey;
  }

  @override
  Future<void> putCard(String id, PutSealedCardRequest request, {CancelToken? cancelToken}) async {
    _guard('putCard $id');
    final l = links[id];
    if (l == null) throw _missing;
    final prior = sentCards[id];
    if (l.status != 'linked' || (prior != null && request.version <= prior.version)) throw _conflict;
    sentCards[id] = request;
    links[id] = _with(l, byMe: true);
  }

  @override
  Future<SealedCardResponse?> getCard(String id, {CancelToken? cancelToken}) async {
    _guard('getCard $id');
    if (!links.containsKey(id)) throw _missing;
    return cards[id];
  }

  @override
  Future<void> deleteCard(String id, {CancelToken? cancelToken}) async {
    _guard('deleteCard $id');
    sentCards.remove(id);
    final l = links[id];
    if (l != null) links[id] = _with(l, byMe: false);
  }
}

/// In-memory [ContentApi]. [weeks] is what a 200 carries (null: the
/// server has nothing — answers 404); [etag] is the server's current tag, and a
/// request already holding it gets [NotModified]. Placeholder copy only.
class FakeContentApi implements ContentApi {
  FakeContentApi({this.weeks, this.etag = '"fake-etag"'});

  PregnancyWeeksResponse? weeks;
  String etag;

  /// When set, every call throws it — e.g. an offline [ApiException].
  ApiException? failWith;

  /// The If-None-Match each call sent, in order.
  final sentEtags = <String?>[];

  /// The `lang` each call asked for, in order.
  final sentLangs = <String>[];

  @override
  Future<Revalidated<PregnancyWeeksResponse>> pregnancyWeeks({
    required String lang,
    String? etag,
    CancelToken? cancelToken,
  }) async {
    sentEtags.add(etag);
    sentLangs.add(lang);
    if (failWith case final failWith?) throw failWith;
    final body = weeks;
    if (body == null) throw const ApiException(code: 'not_found', statusCode: 404);
    if (etag == this.etag) return const NotModified();
    return Modified(body, etag: this.etag);
  }
}

/// In-memory [MaintenanceApi]. Off by default so no flow is stopped by it;
/// set [mode] (and [failWith] for an unreachable server) to force a branch.
class FakeMaintenanceApi implements MaintenanceApi {
  FakeMaintenanceApi({this.mode = 'off', this.message, this.endsAt, this.updatedAt});

  String mode;
  String? message;
  DateTime? endsAt;

  /// When the server's switch last changed — the start of the window.
  DateTime? updatedAt;

  /// When set, every call throws it — e.g. an offline [ApiException].
  ApiException? failWith;

  /// How many times the status was read.
  int calls = 0;

  @override
  Future<MaintenanceStatusResponse> getStatus({CancelToken? cancelToken}) async {
    calls++;
    if (failWith case final failWith?) throw failWith;
    return MaintenanceStatusResponse(mode: mode, message: message, endsAt: endsAt, updatedAt: updatedAt);
  }
}

/// In-memory [ManifestMaintenanceSource]: answers [notice] (null = the
/// manifest could not be read) without touching the network.
class FakeManifestMaintenanceSource extends ManifestMaintenanceSource {
  FakeManifestMaintenanceSource({this.notice}) : super(url: 'https://example.invalid/version.json');

  MaintenanceNotice? notice;

  /// How many times the manifest was read.
  int calls = 0;

  @override
  Future<MaintenanceNotice?> read() async {
    calls++;
    return notice;
  }
}

/// Binds every `Provider<XxxApi>` to a fake. Pass a pre-configured fake to force
/// a branch; omit it for a fresh default.
///
/// This is the canonical list — the e2e entrypoint and the Patrol tests both use
/// it, so they cannot drift apart.
List<Override> e2eApiOverrides({
  FakeAuthApi? auth,
  FakeAccountApi? account,
  FakeSessionsApi? sessions,
  FakeEmergencyQrApi? emergencyQr,
  FakeDeletionApi? deletion,
  FakeDisclosureApi? disclosure,
  FakeGeofenceApi? geofence,
  FakeCareDirectoryApi? careDirectory,
  FakeFamilyLinksApi? familyLinks,
  FakeContentApi? content,
  FakeMaintenanceApi? maintenance,
}) =>
    [
      authApiProvider.overrideWithValue(auth ?? FakeAuthApi()),
      accountApiProvider.overrideWithValue(account ?? FakeAccountApi()),
      sessionsApiProvider.overrideWithValue(sessions ?? FakeSessionsApi()),
      emergencyQrApiProvider.overrideWithValue(emergencyQr ?? FakeEmergencyQrApi()),
      deletionApiProvider.overrideWithValue(deletion ?? FakeDeletionApi()),
      disclosureApiProvider.overrideWithValue(disclosure ?? FakeDisclosureApi()),
      geofenceApiProvider.overrideWithValue(geofence ?? FakeGeofenceApi()),
      careDirectoryApiProvider.overrideWithValue(careDirectory ?? FakeCareDirectoryApi()),
      familyLinksApiProvider.overrideWithValue(familyLinks ?? FakeFamilyLinksApi()),
      contentApiProvider.overrideWithValue(content ?? FakeContentApi()),
      maintenanceApiProvider.overrideWithValue(maintenance ?? FakeMaintenanceApi()),
    ];
