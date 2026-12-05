/// The UI rework component kit (docs/specs/2026-12-03-ui-rework-design.md).
/// Import this one file: `import '../../widgets/ui/ui.dart';`.
///
/// Tokens come from the theme: `context.colors` (AppColors),
/// `context.type` (AppTypography), and the constants in [AppSpace] and
/// [AppRadius].
library;

export '../../theme/app_theme.dart'
    show
        AppColors,
        AppTypography,
        AppSpace,
        AppRadius,
        AppBlur,
        AppMotion,
        AppColorsContext,
        FloodColors,
        SessionFloods;
export 'app_card.dart';
export 'backdrop.dart';
export 'buttons.dart';
export 'charts.dart';
export 'chrome.dart';
export 'count_up.dart';
export 'fields.dart';
export 'indicators.dart';
export 'large_title.dart';
export 'list_row.dart';
export 'motion_figure.dart' show MotionFigure, FigureStyle;
export 'numeral_stepper.dart';
export 'rolling_numeral.dart';
export 'selection.dart';
export 'state_flood.dart';
