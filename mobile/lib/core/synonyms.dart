/// Other names for the same Microsoft skill, so a match on one finds the others.
/// Ported from Community Copilot's Jobs Radar.
const List<List<String>> synonymGroups = [
  ['microsoft 365', 'm365', 'office 365', 'o365'],
  ['entra id', 'entra', 'azure ad', 'azure active directory', 'aad'],
  ['intune', 'endpoint manager', 'mem', 'microsoft endpoint manager'],
  ['sccm', 'configmgr', 'configuration manager', 'mecm', 'config manager'],
  ['exchange online', 'exo', 'exchange'],
  ['sharepoint online', 'spo', 'sharepoint'],
  ['onedrive', 'onedrive for business', 'odb'],
  ['teams', 'microsoft teams'],
  ['purview', 'compliance', 'dlp', 'information protection'],
  ['defender', 'microsoft defender', 'mde', 'defender for endpoint', 'defender for office 365', 'mdo'],
  ['active directory', 'ad ds', 'on-prem ad', 'on-premises active directory'],
  ['azure virtual desktop', 'avd', 'wvd', 'windows virtual desktop'],
  ['windows 365', 'cloud pc'],
  ['power platform', 'power apps', 'power automate', 'powerapps'],
  ['graph', 'microsoft graph', 'graph api'],
  ['powershell', 'ps', 'scripting'],
  ['autopilot', 'windows autopilot'],
  ['conditional access', 'ca policies'],
  ['cross-tenant migration', 'tenant to tenant', 'tenant-to-tenant', 't2t', 'cross tenant'],
  ['modern workplace', 'modern work', 'euc', 'end user computing'],
  ['administrator', 'admin'],
  ['support engineer', 'support', 'helpdesk', 'help desk', 'service desk'],
];

List<String> related(String term) {
  final t = term.toLowerCase().trim();
  for (final g in synonymGroups) {
    if (g.contains(t)) return g;
  }
  return [t];
}
