import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

class CoreMustNotDependOnModule extends DartLintRule {
  CoreMustNotDependOnModule() : super(code: _code);
  static const _modules = [
    'auth',
    'disclosure',
    'home',
    'profile',
    'emergency_card',
    'medications',
    'sessions',
    'account',
    'deletion',
    'geofence_block',
    'family',
    'family_link',
    'pregnancy',
    'vaccinations'
  ];
  static const _code = LintCode(
      name: 'core_must_not_depend_on_module', problemMessage: 'core package must not depend on module packages.');

  @override
  void run(CustomLintResolver resolver, DiagnosticReporter reporter, CustomLintContext context) {
    if (!resolver.path.contains('/packages/core/')) return;
    context.registry.addImportDirective((node) {
      final uri = node.uri.stringValue ?? '';
      void report(String _) => reporter.atNode(node, _code);
      _modules.where((mod) => uri.contains('package:$mod/')).forEach(report);
    });
  }
}
