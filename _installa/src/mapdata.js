// Rigenera MapData.lua dalle tabelle del gioco (wago.tools). Da rifare quando
// una patch aggiunge zone:   node _installa/src/mapdata.js 12.1.7.71586
const fs = require('fs'), path = require('path');
const build = process.argv[2];
if (!/^\d+\.\d+\.\d+\.\d+$/.test(build || '')) { console.log('uso: node mapdata.js <build>, per esempio 12.1.7.71586'); process.exit(1); }
const out = process.argv[3] || path.join(__dirname, '..', '..', 'MapData.lua');

async function table(name) {
	const r = await fetch(`https://wago.tools/db2/${name}/csv?build=${build}`, { headers: { 'User-Agent': 'Mozilla/5.0' } });
	if (!r.ok) throw new Error(`${name}: errore ${r.status}`);
	const lines = (await r.text()).trim().split(/\r?\n/).map(l => l.split(','));
	const head = lines.shift();
	return lines.map(l => Object.fromEntries(head.map((h, i) => [h, l[i]])));
}

(async () => {
	const overlays = await table('WorldMapOverlay'), tiles = {};
	for (const t of await table('WorldMapOverlayTile')) (tiles[t.WorldMapOverlayID] ||= []).push(t);
	const maps = {};
	for (const o of overlays) {
		// Fuori: pezzi legati a una condizione, evidenziazioni col mouse, senza zona.
		if (!tiles[o.ID] || o.PlayerConditionID !== '0' || o.AreaID_0 === '0' || (o.Flags & 3)) continue;
		const w = +o.TextureWidth, h = +o.TextureHeight, cols = Math.ceil(w / 256), n = cols * Math.ceil(h / 256), files = [];
		for (const t of tiles[o.ID]) files[t.RowIndex * cols + +t.ColIndex] = +t.FileDataID;
		if (!n || files.length !== n || Array.from(files).some(f => !f)) continue;
		// I numeri dei file sono quasi sempre in fila: si scrive solo lo scarto.
		(maps[o.UiMapArtID] ||= []).push([w, h, +o.OffsetX, +o.OffsetY, ...files.map((f, i) => i ? f - files[i - 1] : f)].join(' '));
	}
	let s = `-- Generato dai dati del gioco (WorldMapOverlay, build ${build}): i pezzi di\n-- mappa delle zone non ancora esplorate. Non modificare a mano: si rifà con\n-- _installa/src/mapdata.js.\n`
		+ '-- [arte della mappa] = "larghezza altezza x y file, scarto dal file prima..;.."\nlocal _, ns = ...\nns.MapPieces = {\n';
	for (const id of Object.keys(maps).sort((a, b) => a - b)) s += `[${id}]="${[...new Set(maps[id])].join(';')}",\n`;
	fs.writeFileSync(out, s + '}\n');
	console.log(`${Object.keys(maps).length} mappe, ${Math.round(s.length / 1024)} KB`);
})();
