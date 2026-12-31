import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The app's single [ThemeData].
///
/// Almost nothing in the app reads it: the screens are drawn from the `T`
/// tokens, and the kit widgets carry their own colours. What is left is the
/// handful of surfaces Material builds for us — dropdown menus, popup menus —
/// which have no Balsm widget to take their colour from and fall back to the
/// theme.
///
/// That fallback is the trap. `ThemeData` derives `canvasColor` from
/// `colorScheme.surface`, and the default Material 3 scheme's surface is
/// `#FEF7FF` — white with a violet cast. `scaffoldBackgroundColor` was set
/// here, so the pages were white and only the popups were not; a menu opened
/// lilac over a white field. `DropdownButton` paints its menu with
/// `dropdownColor ?? Theme.of(context).canvasColor`, so one unset token
/// coloured every dropdown in the app.
///
/// Setting it on the theme rather than per call site means a dropdown added
/// later is white without anyone remembering to ask for it. `surfaceTintColor`
/// on the menu themes is belt-and-braces: M3 tints a raised Material by its
/// elevation, which would put the same cast back on a white fill.
///
/// The date and time pickers read a *different* token — `DatePickerDialog`
/// takes `DatePickerTheme.of(context).backgroundColor`, which falls back to
/// `colorScheme.surfaceContainerHigh`, not `canvasColor` — so they are set
/// here too. They look like the same bug to a patient and would otherwise be
/// left lilac by a fix that reads like it covered them.
///
/// Lives in its own file so `previews/preview_harness.dart` can mount the same
/// theme the shell does — a preview that is not the app's colour is a preview
/// that lies.
///
/// [highContrast] is the variant `MaterialApp.highContrastTheme` takes, which Flutter picks when the system asks for
/// more contrast (iOS Increase Contrast, Android high-contrast text). It adds only what Material draws itself:
/// the colour scheme, dividers, the outline of a stock text field and its focus ring, at the widths and inks of
/// [ContrastPalette.high] (MASTER.md §7.5: border weights to 2px). The standard theme leaves them at Material's
/// defaults, unchanged.
///
/// [ar] picks the bundled face for text that names none, such as the screens of the account module: without it they
/// are drawn in the phone's own font.
ThemeData balsmTheme({bool ar = false, bool highContrast = false}) => ThemeData(
      useMaterial3: true,
      fontFamily: Typo.bodyFace(ar).fontFamily,
      // An Arabic name in an English screen, and the other way round.
      fontFamilyFallback: Typo.bodyFace(ar).fontFamilyFallback,
      textTheme: ar ? _joinedText : null,
      scaffoldBackgroundColor: AppColors.surface,
      canvasColor: AppColors.surface,
      popupMenuTheme: const PopupMenuThemeData(color: AppColors.surface, surfaceTintColor: Colors.transparent),
      dropdownMenuTheme: const DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(AppColors.surface),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      menuTheme: const MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(AppColors.surface),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      datePickerTheme: const DatePickerThemeData(
        backgroundColor: AppColors.surface,
        headerBackgroundColor: AppColors.surface,
        headerForegroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
      ),
      // TimePickerThemeData carries no surfaceTintColor on this Flutter
      // version; backgroundColor is the whole dialog.
      timePickerTheme: const TimePickerThemeData(
        backgroundColor: AppColors.surface,
        dialBackgroundColor: AppColors.surfaceMuted,
      ),
      // Material's own buttons and links (TextButton, FilledButton) take the scheme's primary. The stock scheme's
      // purple reads at about 6:1 on cream; a scheme seeded from the app accent at full contrast clears 7:1.
      colorScheme: highContrast ? ColorScheme.fromSeed(seedColor: AppColors.hueViolet, contrastLevel: 1) : null,
      dividerTheme: highContrast
          ? DividerThemeData(color: ContrastPalette.high.hairline, thickness: ContrastPalette.high.borderWidth)
          : null,
      inputDecorationTheme: highContrast ? _highContrastInputs : null,
    );

final _highContrastInputs = InputDecorationTheme(
  hintStyle: TextStyle(color: ContrastPalette.high.textHint),
  enabledBorder: OutlineInputBorder(borderSide: ContrastPalette.high.side),
  focusedBorder: OutlineInputBorder(
    borderSide: BorderSide(color: ContrastPalette.high.borderFocus, width: ContrastPalette.high.focusWidth),
  ),
);

/// Material spaces its letters out (0.25 in the text everything inherits), which
/// pulls the joined letters of Arabic apart.
const _joinedText = TextTheme(
  displayLarge: _joined,
  displayMedium: _joined,
  displaySmall: _joined,
  headlineLarge: _joined,
  headlineMedium: _joined,
  headlineSmall: _joined,
  titleLarge: _joined,
  titleMedium: _joined,
  titleSmall: _joined,
  bodyLarge: _joined,
  bodyMedium: _joined,
  bodySmall: _joined,
  labelLarge: _joined,
  labelMedium: _joined,
  labelSmall: _joined,
);

const _joined = TextStyle(letterSpacing: 0);
