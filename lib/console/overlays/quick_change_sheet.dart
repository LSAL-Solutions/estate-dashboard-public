import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';
import '../console_state.dart';
import '../model/estate_data.dart';

/// The quick-change sheet: a few fields, a preview, a pull request.
/// 370 px wide, docked right, a 2 px ink rule on its left.
class QuickChangeSheet extends StatefulWidget {
  const QuickChangeSheet({super.key, required this.form});
  final QuickChange form;

  @override
  State<QuickChangeSheet> createState() => _QuickChangeSheetState();
}

class _QuickChangeSheetState extends State<QuickChangeSheet> {
  late final Map<String, String> _values = {for (final f in widget.form.fields) f: _defaults[f] ?? ''};

  static const Map<String, String> _defaults = {
    'User email': 'jane.doe@contoso.com',
    'Add to group': 'platform-oncall',
    'Group': 'data-analysts',
    'Role': 'Reader',
    'Scope': 'sub-prod',
    'Direction': 'Inbound',
    'Source': '10.20.0.0/16 (branch-b)',
    'Destination subnet': 'snet-app',
    'Port': '443',
    'Protocol': 'Tcp',
    'Action': 'Allow',
    'Service': 'api-svc',
    'Replicas': '5',
  };

  bool get _blocked => widget.form.key == 'rule' && RegExp(r'^(\*|any|0\.0\.0\.0/0|internet)$', caseSensitive: false).hasMatch(_values['Source']!.trim()) && _values['Action']!.toLowerCase() == 'allow';

  (String, int, String, String, List<(String, String)>) get _plan {
    final v = _values;
    switch (widget.form.key) {
      case 'user':
        final bool admin = RegExp('admin').hasMatch(v['Add to group']!);
        return ('Add ${v['User email']} to ${v['Add to group']}', admin ? 2 : 0, admin ? 'Privileged group: two approvers.' : 'Auto-approved by policy: non-privileged group.', 'identity/groups/${v['Add to group']}.tf', [(' ', 'resource "azuread_group_member" "${v['Add to group']!.replaceAll('-', '_')}" {'), ('+', '  member_object_id = data.azuread_user["${v['User email']}"].object_id'), (' ', '}')]);
      case 'role':
        final bool owner = v['Role'] == 'Owner';
        final bool prod = v['Role'] != 'Reader' || v['Scope'] == 'sub-prod';
        return ('Grant ${v['Role']} on ${v['Scope']} to ${v['Group']}', owner ? 2 : prod ? 1 : 0, owner ? 'Owner: two approvers and a written justification.' : prod ? 'Access to production: one approver.' : 'Auto-approved by policy: read-only, non-production.', 'identity/roles/${v['Scope']}.tf', [('+', 'resource "azurerm_role_assignment" "${v['Group']!.replaceAll('-', '_')}_${v['Role']!.toLowerCase()}" {'), ('+', '  scope                = local.scopes["${v['Scope']}"]'), ('+', '  role_definition_name = "${v['Role']}"'), ('+', '}')]);
      case 'rule':
        return ('${v['Action']} ${v['Protocol']} ${v['Port']} from ${v['Source']} to ${v['Destination subnet']}', 1, _blocked ? 'Blocked by policy. Narrow the source to open it.' : 'Network change: one approver, then dev before prod.', 'network/nsg-${v['Destination subnet']}.tf', [('+', 'resource "azurerm_network_security_rule" "rule_210" {'), ('+', '  priority  = 210'), ('+', '  direction = "${v['Direction']}"'), ('+', '  access    = "${v['Action']}"'), ('+', '  protocol  = "${v['Protocol']}"'), ('+', '  source_address_prefix = "${v['Source']!.split(' ').first}"'), ('+', '  destination_port_range = "${v['Port']}"')]);
      default:
        return ('Scale ${v['Service']} from 3 to ${v['Replicas']} replicas', 0, 'Auto-deploys to dev. Production needs one approval.', 'services/${v['Service']}/values.yaml', [('-', 'replicas: 3'), ('+', 'replicas: ${v['Replicas']}')]);
    }
  }

  void _open() {
    final ConsoleState state = ConsoleScope2.of(context);
    final (title, approvers, why, file, code) = _plan;
    final bool blocked = _blocked;
    state.addChange(Change(
      pr: state.nextPr,
      title: title,
      status: blocked ? ChangeStatus.blocked : approvers == 0 ? ChangeStatus.deployingDev : ChangeStatus.awaiting,
      approvedN: 0,
      approvers: approvers,
      files: 1,
      add: code.where((l) => l.$1 == '+').length,
      del: code.where((l) => l.$1 == '-').length,
      by: 'you',
      checks: [('terraform plan', true, null), ('plan: 1 to add, 0 to destroy', true, null), if (blocked) ('policy no-public-ingress', false, 'source is the whole internet'), if (widget.form.key == 'scale') ('cost: +\$1.60/h', true, null)],
      why: why,
      stages: widget.form.key == 'user' ? const [Stage('TENANT', 0, 'waiting')] : approvers == 0 ? const [Stage('DEV', 0.1, '10%'), Stage('PROD', 0, 'waiting')] : const [Stage('DEV', 0, 'waiting'), Stage('PROD', 0, 'waiting')],
      blocked: blocked,
      hasProd: widget.form.key != 'user',
      target: widget.form.key == 'scale' ? 'api' : null,
      code: code,
      file: file,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final ConsoleState state = ConsoleScope2.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final EstateColors colors = context.estate;
    final TextTheme text = Theme.of(context).textTheme;
    final (title, approvers, why, file, code) = _plan;
    return Semantics(
      label: widget.form.title,
      container: true,
      child: Container(
        width: 370,
        decoration: BoxDecoration(color: colors.ground, border: Border(left: BorderSide(color: scheme.onSurface, width: 2))),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(widget.form.title, style: GoogleFonts.newsreader(fontSize: 20, fontWeight: FontWeight.w500, color: scheme.onSurface))),
                OutlinedButton(onPressed: state.closeForm, style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border)), child: const Text('Cancel')),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                children: [
                  for (final f in widget.form.fields) ...[
                    Text(f, style: TextStyle(fontSize: 11.5, color: colors.mutedInk)),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 36,
                      child: TextField(
                        controller: TextEditingController(text: _values[f]),
                        onChanged: (v) => setState(() => _values[f] = v),
                        style: const TextStyle(fontSize: 12.5),
                        decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text('PREVIEW · $file', style: text.labelSmall),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: colors.paper, border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(EstateShape.control)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (sign, line) in code.take(7))
                          Text('$sign $line', style: GoogleFonts.ibmPlexMono(fontSize: 10, color: switch (sign) { '+' => colors.ok, '-' => colors.bad, _ => scheme.onSurface })),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('✓ terraform plan', style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: colors.mutedInk)),
                  if (_blocked) Text('✗ policy no-public-ingress · source is the whole internet', style: GoogleFonts.ibmPlexMono(fontSize: 9.5, color: scheme.primary)),
                  const SizedBox(height: 4),
                  Text(why, style: TextStyle(fontSize: 11, color: _blocked ? scheme.primary : colors.mutedInk)),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _open, style: FilledButton.styleFrom(backgroundColor: scheme.onSurface, foregroundColor: scheme.surface, minimumSize: const Size(0, 36)), child: Text(_blocked ? 'Open PR (will be blocked)' : 'Open pull request')),
                  const SizedBox(height: 6),
                  OutlinedButton(onPressed: state.openComposer, style: OutlinedButton.styleFrom(side: BorderSide(color: colors.border), minimumSize: const Size(0, 36)), child: Text('✦ Edit in composer', style: TextStyle(color: EstateTokens.accents['ember']))),
                  const SizedBox(height: 10),
                  Text('SAME PIPELINE AS THE COMPOSER: CODE, PLAN, POLICY CHECKS, REVIEW, AUDIT', style: text.labelSmall),
                  if (approvers > 0) const SizedBox(height: 2),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
