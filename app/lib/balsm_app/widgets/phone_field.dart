import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';

// An emoji flag glyph, sized to its row rather than to the text scale.
const _flagEmojiSize = 20.0;
// An emoji flag glyph in the country list, sized to its row.
const _flagEmojiSizeLarge = 24.0;

/// Default national-number example (`PhoneInput`'s `placeholder` prop). Digits,
/// so it reads the same in both languages.
const String kPhoneHintExample = '10 1234 5678';

/// The flag for an ISO 3166-1 alpha-2 code, as regional indicator symbols.
String countryFlagEmoji(String code) {
  if (code.length != 2) return '\u{1F3F3}\u{FE0F}';
  return String.fromCharCodes(code.toUpperCase().codeUnits.map((c) => 0x1F1E6 + (c - 0x41)));
}

/// Dial codes longest-first, so `+1` never shadows `+1…` and `+97` never
/// shadows `+971` when a stored number is parsed back apart.
final List<CountryCode> _byDialLength = () {
  final list = CountryCode.all.where((c) => c.dialCode.isNotEmpty).toList()
    ..sort((a, b) => b.dialCode.length.compareTo(a.dialCode.length));
  return list;
}();

/// One stored phone string split into its country and its national part.
///
/// A value that does not start with a known dial code keeps [fallback] and is
/// treated as national digits — numbers saved before this field existed, or
/// pasted local-format, must still show what the patient typed rather than
/// being silently reinterpreted.
({CountryCode country, String national}) splitPhone(String? value, {CountryCode? fallback}) {
  final v = (value ?? '').trim();
  final home = fallback ?? kHomeCountry;
  if (!v.startsWith('+')) return (country: home, national: v);
  final c = _byDialLength.where((c) => v.startsWith(c.dialCode)).firstOrNull;
  if (c != null) return (country: c, national: v.substring(c.dialCode.length).trim());
  return (country: home, national: v);
}

/// The stored form: `+20 10 1234 5678`.
///
/// An empty national part stores nothing at all. A bare dial code would make
/// every untouched field look like a number the patient gave us — and
/// `contactPhoneKey` would start matching providers on it.
String joinPhone(CountryCode country, String national) {
  final n = national.trim();
  return n.isEmpty ? '' : '${country.dialCode} $n';
}

/// Phone entry with a country picker (design: `dialcodes.jsx` `PhoneInput`).
///
/// `.phone-field` — a dial-code button that opens the country sheet, then the
/// national number. [controller] holds the whole value (`+20 10 1234 5678`), so
/// call sites keep reading one string; the split is this widget's business.
class PhoneField extends StatefulWidget {
  const PhoneField({
    required this.controller,
    super.key,
    this.hint = kPhoneHintExample,
    this.onChanged,
    this.semanticsLabel,
    this.autofocus = false,
  });

  /// The visible label above the field ("Phone"), given to the number field's
  /// own semantics node so a screen reader names it before and after typing.
  /// The caller excludes its drawn label from semantics so it is read once.
  final String? semanticsLabel;

  /// The full value, dial code included.
  final TextEditingController controller;
  final String hint;
  final VoidCallback? onChanged;
  final bool autofocus;

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  late CountryCode _country;
  late final TextEditingController _national;

  @override
  void initState() {
    super.initState();
    final parsed = splitPhone(widget.controller.text);
    _country = parsed.country;
    _national = TextEditingController(text: parsed.national);
    widget.controller.addListener(_pullFromOwner);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_pullFromOwner);
    _national.dispose();
    super.dispose();
  }

  /// The owner can rewrite the value out from under us — a profile loading, or
  /// a form resetting. Follow it without clobbering what is being typed.
  void _pullFromOwner() {
    if (!mounted) return;
    final parsed = splitPhone(widget.controller.text, fallback: _country);
    if (parsed.national == _national.text && parsed.country == _country) return;
    setState(() {
      _country = parsed.country;
      _national.text = parsed.national;
    });
  }

  void _push() {
    final next = joinPhone(_country, _national.text);
    if (widget.controller.text != next) {
      widget.controller.removeListener(_pullFromOwner);
      widget.controller.text = next;
      widget.controller.addListener(_pullFromOwner);
    }
    widget.onChanged?.call();
  }

  Future<void> _pickCountry() async {
    final s = AppScope.of(context);
    final picked = await showAppSheet<CountryCode>(
      context,
      name: 'dial_code',
      textDirection: s.dir,
      builder: (_) => _DialCodeSheet(s: s, current: _country),
    );
    if (picked == null || !mounted) return;
    setState(() => _country = picked);
    _push();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    // `.phone-field { align-items: stretch }`. Stretch needs a bounded height,
    // which a form column does not give it, so the row takes its height from
    // the taller child. That is the number field — which means the pair also
    // grows together under a large text scale, rather than the design's fixed
    // 54 clipping the text.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: s.strings.common.ph_country_of(_country.dialCode),
            excludeSemantics: true,
            onTap: _pickCountry,
            child: Pressable(
              onTap: _pickCountry,
              child: Container(
                // `.dial-code { padding: 0 14px }`; the height comes from the row.
                constraints: const BoxConstraints(minHeight: 54),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(
                    color: ContrastPalette.of(context).border,
                    width: ContrastPalette.of(context).outline(1.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(countryFlagEmoji(_country.value), style: const TextStyle(fontSize: _flagEmojiSize, height: 1)),
                    const SizedBox(width: 8),
                    // The dial code is digits: LTR in Arabic too.
                    Text(
                      _country.dialCode,
                      textDirection: TextDirection.ltr,
                      style: Typo.num(size: FontSizes.subhead),
                    ),
                    const SizedBox(width: 1),
                    Icon(LucideIcons.chevronDown, size: 15, color: palette.textTertiary),
                  ],
                ),
              ),
            ),
          ),
          // `.phone-field { gap: 10px }`.
          const SizedBox(width: 10),
          Expanded(
            // Merges into the text field's own node.
            child: Semantics(
              label: widget.semanticsLabel,
              child: TextField(
                controller: _national,
                autofocus: widget.autofocus,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.phone,
                // FR-213: Arabic-Indic digits fold on the way in, everywhere a number
                // is captured.
                onChanged: (v) {
                  final folded = toWesternDigits(v);
                  if (folded != v) {
                    _national.value = TextEditingValue(
                      text: folded,
                      selection: TextSelection.collapsed(offset: folded.length),
                    );
                  }
                  _push();
                },
                style: Typo.num(size: FontSizes.subhead),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  hintStyle: Typo.num(size: FontSizes.subhead, color: palette.textHint),
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    borderSide: BorderSide(color: palette.border, width: palette.outline(1.5)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    borderSide:
                        BorderSide(color: palette.ink(s.accent.main), width: palette.outline(1.5, focused: true)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Searchable country sheet behind the dial-code button (`DialCodePicker`).
///
/// Over [CountryCode.all] — every ISO country, launch markets first, which is
/// the order the design's own curated list uses. Matches on the localized name,
/// the English name, the dial code and the ISO code.
class _DialCodeSheet extends StatefulWidget {
  const _DialCodeSheet({required this.s, required this.current});
  final PatientAppState s;
  final CountryCode current;

  @override
  State<_DialCodeSheet> createState() => _DialCodeSheetState();
}

class _DialCodeSheetState extends State<_DialCodeSheet> {
  final _search = TextEditingController();

  PatientAppState get s => widget.s;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Arabic folding so "مصر" matches whichever spelling is stored, and the
  /// alif/ya/ta-marbuta variants a keyboard actually produces (`dcNorm`).
  static String _fold(String input) => input
      .toLowerCase()
      .replaceAll(RegExp('[ً-ٰٟ]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه');

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final locale = s.lang.value;
    final c = s.strings.common;
    final q = _fold(_search.text.trim());
    final digits = q.replaceAll('+', '');
    final items = CountryCode.all.where((country) {
      if (country.dialCode.isEmpty) return false;
      if (q.isEmpty) return true;
      return _fold(country.name(kCatalog, locale: locale)).contains(q) ||
          _fold(country.englishName).contains(q) ||
          (digits.isNotEmpty && country.dialCode.replaceAll('+', '').contains(digits)) ||
          country.value.toLowerCase().contains(q);
    }).toList();

    return Material(
      color: AppColors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        // `height: 82%`.
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            const SheetGrab(),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        c.ph_country(s.gender),
                        style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  RoundBtn(
                    icon: LucideIcons.x,
                    semanticLabel: c.a11y_close,
                    ghost: true,
                    iconSize: 17,
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 10),
              child: Semantics(
                label: c.ph_country_search,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  textDirection: s.dir,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintStyle: Typo.bodySm(ar: s.rtl).copyWith(color: palette.textHint),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    prefixIcon: Icon(LucideIcons.search, size: 17, color: palette.textTertiary),
                    prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: BalsmWindow.touchTarget),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      borderSide: BorderSide(color: palette.border, width: palette.outline(1.5)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      borderSide:
                          BorderSide(color: palette.ink(s.accent.main), width: palette.outline(1.5, focused: true)),
                    ),
                  ).withUnspokenHint(c.ph_country_search),
                ),
              ),
            ),
            Flexible(
              child: items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(c.ph_no_match, textAlign: TextAlign.center, style: Typo.metaOf(context, ar: s.rtl)),
                    )
                  : ListView.separated(
                      padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 34)),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.ink50),
                      itemBuilder: (_, i) {
                        final country = items[i];
                        final active = country == widget.current;
                        return Semantics(
                          button: true,
                          selected: active,
                          label: '${country.name(kCatalog, locale: locale)} ${country.dialCode}',
                          excludeSemantics: true,
                          onTap: () => Navigator.pop(context, country),
                          child: GestureDetector(
                            onTap: () => Navigator.pop(context, country),
                            behavior: HitTestBehavior.opaque,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
                                child: Row(
                                  children: [
                                    Text(
                                      countryFlagEmoji(country.value),
                                      style: const TextStyle(fontSize: _flagEmojiSizeLarge, height: 1),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        country.name(kCatalog, locale: locale),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Typo.body(ar: s.rtl)
                                            .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      country.dialCode,
                                      textDirection: TextDirection.ltr,
                                      style: Typo.num(
                                        size: FontSizes.bodySm,
                                        color: active
                                            ? ContrastPalette.of(context).ink(s.accent.main)
                                            : palette.textTertiary,
                                      ),
                                    ),
                                    if (active) ...[
                                      const SizedBox(width: 8),
                                      Icon(
                                        LucideIcons.check,
                                        size: 18,
                                        color: ContrastPalette.of(context).ink(s.accent.main),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
