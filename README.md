# All For One: Retail

Interfaccia per **World of Warcraft Retail** (Midnight, 12.1.7). Lo stile resta quello di Blizzard, ma ogni pezzo si accende e si spegne con una spunta.

**[Pagina principale e download](https://github.com/itsPasso/AllForOne#readme)** - la versione per WoW Forever sta nello stesso repository.

- mappa con zone inesplorate, dungeon e ricerca; tracker delle missioni; barra info
- barre delle magie rifinite e **riempite da sole** secondo classe, specializzazione e livello, con anteprima e annulla
- **talenti**: guida mentre sali, build più usate, punti liberi messi al posto giusto
- barre del giocatore e del bersaglio, danni, minaccia, cure al click, controllo prima del pull
- borse per categoria, vendita e riparazione
- **equipaggiamento giusto per la specializzazione**: confronto degli oggetti con i pesi di Pawn e cambio completo con un clic

## In gioco

| comando | cosa fa |
|---|---|
| `/afo` | menu (anche dal pulsante AFO sulla minimappa) |
| `/afo barre` | mette le magie nelle barre |
| `/afo punti` | mette i punti talento liberi |
| `/afo talenti` | guida ai talenti |
| `/afo pull` | controlla se sei pronto per il pull |
| `/afo codice` | copia le tue impostazioni o incolla quelle di un amico |
| `/afo rari` | accende o spegne gli avvisi di rari e tesori (RareScanner, spento di partenza) |
| `/afo unlock` / `/afo lock` | sposta i pezzi |
| `/afo reset` | rimette i pezzi al posto di partenza |
| `/afo upgrade` | ricontrolla le borse in cerca di oggetti migliori |

## Aggiornamenti

L'installer lascia messa la spunta "Tieni tutto aggiornato da solo": all'accesso a Windows e ogni giorno alle 17:30 `_aggiorna/aggiorna.ps1` prende da GitHub la versione nuova di All For One: Retail e da CurseForge gli altri add-on. Le versioni di Retail hanno il tag `retail-vX.Y.Z` e uno zip `AllForOneRetail-X.Y.Z.zip`; "latest" resta sempre quella per Forever.

## Compilare l'installer

`powershell -ExecutionPolicy Bypass -File _installa\src\build.ps1`

La cartella dell'add-on si chiama ancora `RetailBeta`, il nome di lavorazione: non rinominarla, o si perdono le impostazioni.

## Crediti

- Le build dei talenti arrivano da [ZugZug Specs](https://www.curseforge.com/wow/addons/zugzug-specs), che l'installer può scaricare da CurseForge insieme agli altri add-on.
- L'ordine delle rotazioni e i dati delle mappe vengono dalle tabelle del gioco.
