// Makes LevelPlanner/Portals.lua: the portal, boat and zeppelin network the
// game's own waypoints use (WaypointNode/Edge tables), with each requirement.
// Run after a patch:  node tools/portals.js <folder with the csv files> <build>
// csv files: https://wago.tools/db2/<Table>/csv?build=<build> for WaypointNode,
// WaypointEdge, WaypointSafeLocs, PlayerCondition, ModifierTree, ContentTuning
const fs = require('fs'), path = require('path');
const [dir, build] = process.argv.slice(2);
function csv(name) {
  const s = fs.readFileSync(path.join(dir, name + '.csv'), 'utf8'), rows = [];
  let r = [], c = '', q = false;
  for (let i = 0; i < s.length; i++) {
    const h = s[i];
    if (q) { if (h == '"') { if (s[i + 1] == '"') { c += '"'; i++; } else q = false; } else c += h; }
    else if (h == '"') q = true;
    else if (h == ',') { r.push(c); c = ''; }
    else if (h == '\n') { r.push(c.replace(/\r$/, '')); rows.push(r); r = []; c = ''; }
    else c += h;
  }
  const H = rows.shift();
  return rows.map(x => Object.fromEntries(H.map((k, i) => [k, x[i]])));
}
const by = (rows) => Object.fromEntries(rows.map(r => [r.ID, r]));
const N = by(csv('WaypointNode')), L = by(csv('WaypointSafeLocs')), PC = by(csv('PlayerCondition')), CT = by(csv('ContentTuning'));
const MT = by(csv('ModifierTree')), kids = {};
for (const m of Object.values(MT)) (kids[m.Parent] = kids[m.Parent] || []).push(m);
const E = csv('WaypointEdge');

// Conditions -> Lua: {"all"|"any", ...}, {"not", c}, {"f", 1 Horde|2 Alliance}, {"lvl", n},
// {"q", done}, {"on", quest}, {"sp", spells...}, {"cl", class}. Unreadable ones become 0 = unknown.
const HORDE = '1309324210', ALLY = '-1321907123';
const UNKNOWN = 0;
const all = a => { a = a.filter(x => x !== null); return a.length == 0 ? null : a.length == 1 ? a[0] : ['all', ...a]; };
function mod(m, depth) {
  const op = +m.Operator, t = +m.Type, a = +m.Asset;
  if (depth > 6) return UNKNOWN;
  if (op == 4 || op == 8) {
    const c = (kids[m.ID] || []).map(k => mod(k, depth + 1)).filter(x => x !== null);
    if (op == 4) return all(c);
    return +m.Amount > 1 || !c.length ? UNKNOWN : ['any', ...c];
  }
  let c = UNKNOWN;
  if (t == 2) c = cond(a, depth + 1);
  else if (t == 110) c = ['q', a];
  else if (t == 84) c = ['on', a];
  else if (t == 116) c = ['f', a == 0 ? 1 : 2];
  else if (t == 26) c = ['cl', a];
  if (c === null) return op == 3 ? UNKNOWN : null;
  if (op == 3) return c === UNKNOWN ? UNKNOWN : ['not', c];
  return op == 2 ? c : UNKNOWN;
}
function logic(vals, l, make) { // two bits a pair: 1 and, 2 or; from bit 16: negated
  l = +l;
  const parts = vals.map((v, i) => v == '0' || v === undefined ? null : ((l >> (16 + i)) & 1 ? ['not', make(+v)] : make(+v))).filter(x => x);
  if (!parts.length) return null;
  return parts.length > 1 && (l & 3) == 2 ? ['any', ...parts] : all(parts);
}
function cond(id, depth = 0) {
  if (!id || id == '0') return null;
  const p = PC[id];
  if (!p || depth > 6) return UNKNOWN;
  const out = [];
  if (p.RaceMasks_0 && p.RaceMasks_0 != '0') out.push(p.RaceMasks_0 == HORDE ? ['f', 1] : p.RaceMasks_0 == ALLY ? ['f', 2] : UNKNOWN);
  if (+p.ClassMask > 0) out.push(Number.isInteger(Math.log2(+p.ClassMask)) ? ['cl', Math.log2(+p.ClassMask) + 1] : UNKNOWN);
  if (+p.ContentTuningID > 0) { const c = CT[p.ContentTuningID], lv = c && +(c.MinLevelSquish || c.MinLevel); out.push(lv > 0 ? ['lvl', lv] : UNKNOWN); }
  out.push(logic([0, 1, 2, 3].map(i => p['PrevQuestID_' + i]), p.PrevQuestLogic, v => ['q', v]));
  out.push(logic([0, 1, 2, 3].map(i => p['CurrQuestID_' + i]), p.CurrQuestLogic, v => ['on', v]));
  const sp = [0, 1, 2, 3].map(i => p['SpellID_' + i]).filter(v => v && v != '0').map(Number);
  if (sp.length) out.push(['sp', ...sp]);
  if (+p.AreaID_0 || +p.AuraSpellID_0 || +p.WorldStateExpressionID || +p.CurrencyCount_0) out.push(UNKNOWN);
  if (+p.ModifierTreeID) out.push(MT[p.ModifierTreeID] ? mod(MT[p.ModifierTreeID], depth + 1) : UNKNOWN);
  return all(out);
}
const lua = c => typeof c == 'number' ? String(c) : typeof c == 'string' ? JSON.stringify(c) : '{' + c.map(lua).join(',') + '}';

const conds = [], condIx = {};
function condRef(c) {
  if (c === null) return 0;
  const s = lua(c);
  if (!condIx[s]) { conds.push(s); condIx[s] = conds.length; }
  return condIx[s];
}
const used = {}, nodes = [], edges = [];
function node(id) {
  if (used[id]) return used[id];
  const n = N[id], l = L[n.SafeLocID];
  nodes.push(l ? `{${l.MapID},${Math.round(l.Pos_0)},${Math.round(l.Pos_1)},${n.WaypointMapVolumeID}}` : '{}');
  return used[id] = nodes.length;
}
let skipped = 0;
for (const e of E) {
  const a = N[e.Start], b = N[e.End];
  const raw = +e.Field_8_1_5_29281_005, flags = +e.Flags;
  if (!a || !b || !L[b.SafeLocID] || /DNT|Gala of Gifts/.test(a.Name_lang + b.Name_lang) || raw >= 10000 || raw < 0) { skipped++; continue; }
  const c = all([cond(e.PlayerConditionID), cond(a.PlayerConditionID), cond(b.PlayerConditionID)]);
  const la = L[a.SafeLocID], lb = L[b.SafeLocID];
  if (!la && !/"sp"/.test(lua(c === null ? 0 : c))) { skipped++; continue; } // cast from anywhere: only spells that can be checked
  let sec = raw;
  const text = a.Name_lang;
  // the table's costs are preferences: a portal it would rather avoid costs 300, but takes no longer
  if (/portal|teleport|waygate|rift/i.test(text)) sec = Math.min(sec, 45); else sec = Math.min(sec, 300);
  if (la && la.MapID == lb.MapID && !+a.WaypointMapVolumeID && !+b.WaypointMapVolumeID && !/^(take|ride|use|speak|talk|board)|portal/i.test(text))
    sec = Math.max(sec, Math.round(Math.hypot(la.Pos_0 - lb.Pos_0, la.Pos_1 - lb.Pos_1) / 15));
  const said = /^(take|ride|use|speak|talk|board|create|traverse|cross|leap|jump|enter|portal)/i.test(text) && la?.MapID != undefined || !la ? text : '';
  edges.push(`{${node(e.Start)},${node(e.End)},${sec},${condRef(c)},${flags & 2 ? 1 : 0},${JSON.stringify(said)}}`);
}
const out = `-- Varuz Forever level planner: portals, boats and zeppelins. Made by
-- tools/portals.js from the game's waypoint tables, build ${build}. Don't edit.
local ADDON, ns = ...
if not ns.LV then return end
ns.LV.Portals = {
-- place: { continent, north, west, inside (0 = open world) }; {} = cast it anywhere
nodes = {
${nodes.join(',\n')}
},
-- link: { from, to, seconds, requirement, both ways, text }
edges = {
${edges.join(',\n')}
},
-- requirements (0 = can't be read from here)
needs = {
${conds.join(',\n')}
},
}
`;
fs.writeFileSync(path.join(__dirname, '..', 'LevelPlanner', 'Portals.lua'), out);
console.log(`${nodes.length} places, ${edges.length} links, ${conds.length} requirements, ${skipped} skipped, ${conds.filter(c => c == '0').length} fully unknown, ${out.length} bytes`);
