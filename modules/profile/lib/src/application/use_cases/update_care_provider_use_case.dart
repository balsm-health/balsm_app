import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/care_provider.dart';
import '../../domain/events/health_profile_updated.dart';
import '../../domain/value_objects/care_provider_type.dart';
import '../../infrastructure/drift/drift_care_providers_data_source.dart';
import '../ports/care_providers_data_source.dart';
import 'add_care_provider_use_case.dart';

/// Edits an existing [CareProvider] in place.
///
/// `home.jsx` turned the care-team card's remove button into an edit button —
/// a provider's phone or clinic changes far more often than the provider does,
/// and re-adding them lost their attached files. Editing keeps the row id, so
/// the files stay attached.
///
/// Field rules are [AddCareProviderUseCase]'s: only the name is required,
/// values are trimmed, and anything past the length ceiling is truncated
/// rather than rejected. Phone numbers arrive already normalized (FR-213).
///
/// `provider` is the entry as the form opened on it. What the patient left as
/// it was there is kept as it is stored now: it may have come from another
/// phone while the form was open. One that was deleted meanwhile is a
/// [NotFoundFailure]: saving does not bring it back.
///
/// On-device SQLCipher only: no network call, and no provider detail in logs.
class UpdateCareProviderUseCase {
  const UpdateCareProviderUseCase({
    required CareProvidersDataSource providers,
    required EventBus eventBus,
  })  : _providers = providers,
        _bus = eventBus;

  final CareProvidersDataSource _providers;
  final EventBus _bus;

  Future<AppResult<CareProvider>> execute({
    required UserId userId,
    required CareProvider provider,
    required CareProviderType type,
    required String name,
    String? specialty,
    String? phone,
    String? phone2,
    String? email,
    String? clinic,
    String? address,
    String? mapUrl,
    String? notes,
  }) async {
    String? clean(String? value, {int max = AddCareProviderUseCase.maxFieldLength}) {
      final trimmed = value?.trim() ?? '';
      if (trimmed.isEmpty) return null;
      return trimmed.length > max ? trimmed.substring(0, max) : trimmed;
    }

    final cleanName = clean(name);
    if (cleanName == null) {
      return AppResult.failure(const ValidationFailure('Provider name is required'));
    }

    try {
      final stored = await _providers.find(provider.id, scope: provider.healthProfileId);
      if (stored == null) return AppResult.failure(const NotFoundFailure('care provider'));
      String? edited(
        String? value,
        String? Function(CareProvider p) of, {
        int max = AddCareProviderUseCase.maxFieldLength,
      }) =>
          editedSince(clean(value, max: max), since: clean(of(provider), max: max), stored: of(stored));
      final updated = CareProvider(
        id: provider.id,
        healthProfileId: provider.healthProfileId,
        type: editedSince(type, since: provider.type, stored: stored.type),
        name: editedSince(cleanName, since: clean(provider.name), stored: stored.name)!,
        specialty: edited(specialty, (p) => p.specialty),
        phone: edited(phone, (p) => p.phone),
        phone2: edited(phone2, (p) => p.phone2),
        email: edited(email, (p) => p.email),
        clinic: edited(clinic, (p) => p.clinic),
        address: edited(address, (p) => p.address),
        mapUrl: edited(mapUrl, (p) => p.mapUrl),
        notes: edited(notes, (p) => p.notes, max: AddCareProviderUseCase.maxNotesLength),
        // The row keeps the date it was first saved.
        createdAt: provider.createdAt,
      );
      await _providers.put(provider.id, updated, scope: provider.healthProfileId);

      _bus.publish(HealthProfileUpdated(userId: userId, fieldChanged: 'care_provider_updated'));

      return AppResult.success(updated);
    } on Object catch (e) {
      return AppResult.failure(StorageFailure(e.toString()));
    }
  }
}

final updateCareProviderUseCaseProvider = Provider<UpdateCareProviderUseCase>((ref) {
  return UpdateCareProviderUseCase(
    providers: ref.watch(careProvidersDataSourceProvider),
    eventBus: ref.watch(eventBusProvider),
  );
});
