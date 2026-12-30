// Rigenera SpellData.lua: l'ordine della rotazione viene dalle tabelle del gioco
// (wago.tools), la divisione per tipo è scritta qui sotto a mano. Da rifare a
// ogni patch:   node _installa/src/spelldata.js 12.1.7.71586 [cartella dei csv]
// Con la cartella non riscarica le tabelle che ci sono già.
const fs = require('fs'), path = require('path');
const build = process.argv[2], cache = process.argv[3];
if (!/^\d+\.\d+\.\d+\.\d+$/.test(build || '')) { console.log('uso: node spelldata.js <build>, per esempio 12.1.7.71586'); process.exit(1); }
const out = path.join(__dirname, '..', '..', 'SpellData.lua');

// b potenti   a difese attive da difensore   i interruzione   d difesa e cure su di sé
// c controllo   m movimento   u utilità, dissoluzioni, aiuti agli altri
// p preparazione: potenziamenti, veleni, famigli, forme, resurrezioni   x mai nelle barre
const KIND = {
	Warrior: {
		b: [376079, 1719, 227847, 385059],
		a: [2565, 190456, 1277297], i: [6552, 386071], t: [355, 1161],
		d: [871, 12975, 23920, 118038, 184364, 1160, 97462, 202168, 34428, 18499, 384100],
		m: [100, 6544, 3411, 1244088], c: [107570, 46968, 5246, 12323, 1715], u: [64382, 384110],
		p: [6673, 386164, 386196, 386208],
	},
	Paladin: {
		b: [31884, 389539, 216331], i: [96231], t: [62124],
		d: [498, 403876, 31850, 86659, 642, 184662, 432459, 85673, 633, 19750, 31821],
		m: [190784], c: [853, 115750, 20066, 10326], u: [1044, 1022, 204018, 6940, 4987, 213644, 440013, 391054, 432472],
		p: [465, 32223, 183435, 433568, 433583, 7328, 212056],
		x: [5502, 13819, 23214, 34767, 34769, 69820, 69826, 73629, 73630, 121183, 270562, 270564, 290608, 363613, 453785],
	},
	Hunter: {
		b: [288613, 19574, 466904, 264667], i: [147362, 187707],
		d: [186265, 109304, 264735, 53480, 5384], m: [781, 186257, 190925],
		c: [187650, 19577, 474421, 109248, 187698, 5116, 213691, 236776, 1513, 195645], u: [34477, 19801, 257284, 272651],
		p: [883, 83242, 83243, 83244, 83245, 982, 136, 2641, 199483],
		// Le prime valgono per tutti: attacco automatico, volo, giocattoli di mestiere.
		x: [6603, 75, 1229376, 1231411, 1232995, 372608, 372610, 361584, 403092, 425782, 436854, 431280, 382499, 382501, 1462, 1515, 1543, 6197, 6991, 61648, 125050, 127933, 321297, 209997, 210000],
	},
	Rogue: {
		b: [13750, 121471, 360194, 51690], i: [1766],
		d: [1966, 5277, 31224, 185311, 1856], m: [36554, 2983, 195457],
		c: [408, 1833, 6770, 1776, 2094], u: [5938, 57934, 1725, 114018],
		p: [2823, 381664, 8679, 315584, 381637, 5761, 3408, 1784],
		x: [921, 1804, 56814, 199736, 212205, 1298826],
	},
	Priest: {
		b: [228260, 10060, 200183, 472433, 64843, 62618, 421453], i: [15487],
		d: [17, 19236, 47585, 15286, 586, 2061], m: [121536],
		c: [8122, 205364, 9484, 605], u: [527, 213634, 440006, 528, 32375, 33206, 47788, 73325, 108968],
		p: [21562, 232698, 2006, 212036], x: [453, 1706, 2096, 215769],
	},
	'Death Knight': {
		b: [49028, 42650, 279302, 1249658, 46585], i: [47528], t: [56222],
		d: [48792, 48707, 55233, 49039, 48743, 51052], m: [48265, 212552],
		c: [49576, 221562, 207167, 108199, 45524], u: [61999, 1263569],
		p: [46584], x: [3714, 111673, 127344, 53428, 50977],
	},
	Shaman: {
		b: [114050, 114051, 114052, 2825, 32182, 108280, 98008, 384352], i: [57994],
		d: [108271, 198103, 8004], m: [58875, 192063, 196884, 192077, 2645],
		c: [51514, 192058, 51485, 51490, 2484, 305483], u: [370, 378773, 77130, 51886, 440012, 8143, 383013, 378081, 79206, 108287],
		p: [462854, 192106, 52127, 382021, 457481, 33757, 318038, 462757, 974, 2008, 212048],
		x: [546, 556, 6196, 210873, 211004, 211010, 211015, 269352, 277778, 277784, 309328],
	},
	Mage: {
		b: [365350, 190319, 84714, 80353, 205025], i: [2139],
		d: [11426, 235313, 235450, 45438, 414658, 342245, 55342, 110959, 66, 414664, 235219], m: [1953, 212653],
		c: [118, 383121, 122, 113724, 31661, 157980, 157997, 120], u: [30449, 475],
		p: [1459, 31687, 190336], x: [130, 131784, 28271, 28272, 61025, 61305, 61721, 61780, 126819, 161353, 161354, 161355, 161372, 277787, 277792, 321395, 391622, 460392],
	},
	Warlock: {
		b: [205180, 1122, 265187, 442726, 1257052, 1276452, 1276467, 1276672], i: [119898],
		d: [104773, 108416, 234153], m: [48018, 48020, 111771, 111400],
		c: [6789, 30283, 5484, 5782, 710], u: [702, 1714, 334275, 1271802, 20707, 333889, 80240, 385899],
		p: [108503, 688, 697, 691, 366222, 30146, 6201, 29893, 698, 342601],
		x: [126, 1098, 5697, 5784, 23161],
	},
	Monk: {
		b: [322109, 123904, 132578, 322118, 325197, 443028], i: [116705], t: [115546],
		a: [119582, 322507, 1241059, 115399], d: [115203, 122470, 122278, 122783, 322101, 116670],
		m: [109132, 115008, 101545, 116841, 101643, 119996], c: [119381, 115078, 116844, 116095, 198898],
		u: [218164, 115450, 116849, 115315], p: [115178, 212051], x: [125883, 126892, 126895],
	},
	Druid: {
		b: [194223, 102560, 106951, 102543, 50334, 102558, 391528, 205636, 33891, 740], i: [106839, 78675], t: [6795],
		a: [192081, 22842, 155835], d: [22812, 61336, 108238, 124974, 8936, 774, 18562, 48438],
		m: [1850, 252216, 102401, 106898], c: [5211, 99, 339, 102359, 132469, 102793, 22570, 33786, 2637, 127757],
		u: [2782, 440015, 88423, 2908, 29166, 20484, 474750, 102342], p: [1126, 5487, 768, 24858, 197625, 783, 5215, 50769, 212040],
		x: [5225, 210065, 210053, 114282, 165962],
	},
	'Demon Hunter': {
		b: [191427, 187827, 1217605, 370965, 1246167], i: [183752, 202137], t: [185245],
		a: [203720, 204021], d: [198589, 196718, 1241937], m: [195072, 1234796, 189110],
		c: [179057, 1234195, 217832, 207684, 202138], u: [278326, 188501, 1251417], x: [131347],
	},
	Evoker: {
		b: [375087, 390386, 403631, 404977], i: [351338], d: [363916, 374348, 374227, 1291636, 360995], m: [358267, 370665, 374968],
		c: [358385, 360806, 372048], u: [365585, 360823, 374251, 357170, 408233, 412710, 406732],
		p: [364342, 369459, 361227, 361178],
	},
};
// Cure dei guaritori, dalla più usata: nella barra principale vengono prima dei danni.
const HEALS = {
	105: [774, 8936, 33763, 18562, 48438, 145205, 132158],
	65: [20473, 85673, 85222, 19750, 82326, 156322, 53563, 156910, 200025, 114165],
	256: [47540, 17, 194509, 2061, 33076, 200829, 1253593],
	257: [2050, 34861, 33076, 2061, 2060, 596, 120517],
	264: [61295, 77472, 1064, 73920, 5394, 8004, 73685, 974],
	270: [115151, 116670, 124682, 116680, 115175, 399491, 115313],
	1468: [364343, 366155, 355936, 367226, 360995, 355913, 373861, 370537, 359816, 363534],
};
const CLASS = ['', 'Warrior', 'Paladin', 'Hunter', 'Rogue', 'Priest', 'Death Knight', 'Shaman', 'Mage', 'Warlock', 'Monk', 'Druid', 'Demon Hunter', 'Evoker'];
const LONG = 60; // secondi di ricarica: da qui in su una magia di rotazione è "potente"

async function table(name) {
	const file = cache && path.join(cache, name + '.csv');
	let text;
	if (file && fs.existsSync(file)) text = fs.readFileSync(file, 'utf8');
	else {
		const r = await fetch(`https://wago.tools/db2/${name}/csv?build=${build}`, { headers: { 'User-Agent': 'Mozilla/5.0' } });
		if (!r.ok) throw new Error(`${name}: errore ${r.status}`);
		text = await r.text();
	}
	// Tra virgolette ci possono essere virgole e righe a capo.
	let lines;
	if (!text.includes('"')) lines = text.trim().split(/\r?\n/).map(l => l.split(','));
	else {
		lines = [];
		let row = [], cell = '', quoted = false;
		for (const c of text.trim().replace(/\r/g, '') + '\n') {
			if (c === '"') quoted = !quoted;
			else if (quoted || (c !== ',' && c !== '\n')) cell += c;
			else { row.push(cell); cell = ''; if (c === '\n') { lines.push(row); row = []; } }
		}
	}
	const head = lines.shift();
	return lines.map(l => Object.fromEntries(head.map((h, i) => [h, l[i]])));
}

(async () => {
	const names = {}, cd = {}, charge = {}, kind = {}, owner = {};
	for (const s of await table('SpellName')) names[s.ID] = s.Name_lang;
	for (const c of await table('SpellCategory')) charge[c.ID] = +c.ChargeRecoveryTime / 1000;
	for (const c of await table('SpellCooldowns')) if (c.DifficultyID === '0') cd[c.SpellID] = Math.max(+c.CategoryRecoveryTime, +c.RecoveryTime) / 1000;
	for (const c of await table('SpellCategories')) if (c.DifficultyID === '0' && charge[c.ChargeCategory]) cd[c.SpellID] = Math.max(cd[c.SpellID] || 0, charge[c.ChargeCategory]);
	for (const cls in KIND) for (const k in KIND[cls]) for (const id of KIND[cls][k]) {
		if (!names[id]) console.log(`non esiste più: ${id} (${cls} ${k})`);
		if (kind[id]) console.log(`doppia: ${id} ${names[id]} (${owner[id]} e ${cls})`);
		kind[id] = k === 't' ? 'u' : k; owner[id] = cls;
	}
	const spec = Object.fromEntries((await table('ChrSpecialization')).map(s => [s.ID, s])), rotation = {};
	const steps = await table('AssistedCombatStep');
	for (const a of await table('AssistedCombat')) {
		const s = spec[a.ChrSpecializationID];
		if (!s) continue;
		const list = steps.filter(x => x.AssistedCombatID === a.ID).sort((x, y) => x.OrderIndex - y.OrderIndex).map(x => +x.SpellID);
		rotation[s.ID] = [...new Set(list)].filter(id => names[id]);
		for (const id of rotation[s.ID]) if (!kind[id] && cd[id] >= LONG) { kind[id] = 'b'; owner[id] = CLASS[s.ClassID]; }
	}
	// Portali e teletrasporti: restano nel libro.
	const classes = new Set((await table('SkillLine')).filter(s => s.CategoryID === '7').map(s => s.ID));
	for (const a of await table('SkillLineAbility')) if (classes.has(a.SkillLine) && /^(Portal|Teleport|Portale|Teletrasporto)\b/.test(names[a.Spell] || '') && !kind[a.Spell]) { kind[a.Spell] = 'x'; owner[a.Spell] = 'Portale'; }
	// Magie attive di razza.
	const races = new Set((await table('SkillLine')).filter(s => /^Racial - /.test(s.DisplayName_lang)).map(s => s.ID));
	const lines = await table('SkillLineAbility'), racial = new Set();
	for (const a of lines) if (races.has(a.SkillLine) && names[a.Spell] && cd[a.Spell] >= 30 && !kind[a.Spell]) racial.add(+a.Spell);
	for (const id of racial) { kind[id] = 'r'; owner[id] = 'Razza'; }

	const groups = {};
	for (const id in kind) (groups[kind[id]] ||= []).push(+id);
	const lua = (key, list) => `\t[${key}] = "${list.join(' ')}",\n`;
	let s = `-- Generato da _installa/src/spelldata.js (build ${build}): non modificare a mano.\n`
		+ '-- ns.Rotation: la rotazione assistita di Blizzard, dalla magia più urgente.\n'
		+ '-- ns.Heals: le cure dei guaritori. ns.SpellKinds: b potenti, a difese attive,\n'
		+ '-- i interruzione, d difesa, c controllo, m movimento, u utilità, r razza,\n'
		+ '-- p preparazione, x mai nelle barre.\nlocal _, ns = ...\n\nns.Rotation = {\n';
	for (const id of Object.keys(rotation).sort((a, b) => a - b)) s += lua(id, rotation[id]);
	s += '}\n\nns.Heals = {\n';
	for (const id in HEALS) s += lua(id, HEALS[id].filter(x => names[x]));
	s += '}\n\nns.SpellKinds = {\n';
	for (const k of Object.keys(groups).sort()) {
		// Dentro ogni tipo resta l'ordine scritto qui sopra, classe per classe.
		const order = Object.values(KIND).flatMap(c => Object.values(c).flat());
		const rank = id => { const i = order.indexOf(id); return i < 0 ? 1e6 : i; };
		s += lua(`"${k}"`, groups[k].sort((a, b) => rank(a) - rank(b)));
	}
	fs.writeFileSync(out, s + '}\n');
	console.log(`${Object.keys(rotation).length} specializzazioni, ${Object.keys(kind).length} magie divise per tipo, ${racial.size} di razza, ${Math.round(s.length / 1024)} KB`);
})();
