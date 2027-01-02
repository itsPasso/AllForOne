# All For One!

Interfaccia per World of Warcraft, in due versioni. Scegli quella del gioco che usi:

| | WoW Forever | WoW Retail (Midnight) |
|---|---|---|
| **Download** | **[Scarica per Forever](https://github.com/itsPasso/AllForOne/releases/latest/download/Installa.All.For.One.exe)** | **[Scarica per Retail](https://github.com/itsPasso/AllForOne/releases/download/retail-v0.4.10/Installa.All.For.One.Retail.exe)** |
| Nome | All For One! | All For One: Retail |
| Versione | [ultima](https://github.com/itsPasso/AllForOne/releases/latest) | [0.4.10](https://github.com/itsPasso/AllForOne/releases/tag/retail-v0.4.10) |
| Dettagli | [qui sotto](#all-for-one-per-forever) | [qui sotto](#all-for-one-retail) |

Scarica, chiudi WoW e avvia il programma: ti guida passo passo. Non è firmato, quindi Windows può chiedere conferma ("Ulteriori informazioni" > "Esegui comunque"). Se il browser blocca il file, nella pagina della versione c'è lo stesso programma in uno zip.

# All For One per Forever

Interfaccia completa per **World of Warcraft Forever** (client 1.60, Interface 16001).

- barre delle spell a esagono, menu a icone, borse unite, barra XP e barra info da parte a parte
- quest tracker con distanze e **freccia GPS** verso obiettivi, PNG e segnalini della mappa
- due stili: **A** (interfaccia completa) e **B** (grafica di Blizzard, archi di vita e mana attorno al personaggio)
- griglia con calamita per spostare ogni pezzo (`/afo unlock`, oppure Shift + trascina)
- assistente professioni, guida "cosa fare adesso", minaccia, testo di combattimento

## Installazione

1. Scarica **Installa All For One.exe** dall'[ultima versione](https://github.com/itsPasso/AllForOne/releases/latest/download/Installa.All.For.One.exe).
2. Chiudi WoW Forever e avvia il programma: ti guida passo passo.
   - trova la cartella di WoW Forever
   - ti chiede la chiave API di CurseForge (gratuita, personale: <https://console.curseforge.com/>) e la verifica
   - scarica All For One e gli add-on che servono (Questie, SkillUp Forever, GatherLite, Forever Dual Gathering, BugSack, Pawn, DungeonJournal, QuestIT per le quest in italiano ...) nelle versioni per Forever
   - imposta l'aggiornamento automatico di tutto, **All For One compreso**: all'accesso a Windows e ogni giorno alle 18
3. Apri WoW Forever.

Il programma non è firmato: Windows può chiedere conferma ("Ulteriori informazioni" > "Esegui comunque"). Il codice sorgente è in `_installa/src`.

## In gioco

| comando | cosa fa |
|---|---|
| `/afo` | elenco dei comandi |
| `/afo opzioni` | impostazioni |
| `/afo unlock` / `/afo lock` | sposta le parti dell'interfaccia |
| `/afo versione a` / `/afo versione b` | cambia stile (poi `/reload`). Si parte dalla B: grafica Blizzard, archi della vita, minimappa in alto a destra |
| `/afo segui` | la freccia segue da sola la guida delle missioni |
| `/afo profilo` | salva, carica e condividi la disposizione |
| `/afo console` | rimette tutto al posto di partenza |
| `/afo upgrade` | cerca nelle borse oggetti migliori di quelli che porti (serve Pawn) |

# All For One: Retail

Interfaccia per **World of Warcraft Retail** (Midnight, 12.1.7). Lo stile resta quello di Blizzard, ma ogni pezzo si accende e si spegne con una spunta.

- mappa con zone inesplorate, dungeon e ricerca; tracker delle missioni; barra info
- barre delle magie **riempite da sole** secondo classe, specializzazione e livello, con anteprima e annulla
- **talenti**: guida mentre sali, build più usate, punti liberi messi al posto giusto
- barre del giocatore e del bersaglio, danni, minaccia, cure al click, controllo prima del pull
- borse per categoria, vendita e riparazione
- **equipaggiamento giusto per la specializzazione**: confronto degli oggetti e cambio completo con un clic

Si aggiorna **da solo**, All For One: Retail compreso: all'accesso a Windows e ogni giorno alle 17:30. La spunta è già messa e le impostazioni restano.

La [chiave di CurseForge](https://console.curseforge.com/) (gratuita, personale) serve solo se vuoi anche gli altri add-on:

- **arrivano da soli:** World Quest Tracker, RareScanner (spento di partenza, si accende dal menu), HandyNotes con TravelGuide, Raider.IO, Pawn, ZugZug Specs, Simulationcraft, BugSack e BugGrabber
- **da prendere a mano**, perché gli autori non permettono di scaricarli da altri programmi: Deadly Boss Mods e il suo modulo per i dungeon, Auctionator, Mythic Dungeon Tools, Platynator, GatherMate2, Leatrix Maps. Alla fine l'installer mostra i link

Hai la 0.4.4? Scarica la versione nuova e avviala sopra: è l'ultima volta che serve.

In gioco: `/afo` apre il menu, come il pulsante AFO sulla minimappa. Tutti i comandi e il codice sorgente sono nel [ramo retail](https://github.com/itsPasso/AllForOne/tree/retail).

# Crediti

- Font Barlow e Marcellus SC: SIL Open Font License (`Media/Fonts`).
- Icone del menu: [Lucide](https://lucide.dev), licenza ISC (`Media/Icons/LICENSE-Lucide.txt`).
- Dati di missioni e PNG (Forever): [Questie](https://github.com/Questie/Questie), che il programma di installazione scarica da solo.
- Quest in italiano (Forever): traduzioni di [QuestIT](https://www.curseforge.com/wow/addons/questit-forever), con l'aiuto della comunità Discord di QuestIT. #italyforazeroth https://italy-for-azeroth.vercel.app/ . All For One legge i testi dall'addon QuestIT installato, non li include.
- Build dei talenti (Retail): [ZugZug Specs](https://www.curseforge.com/wow/addons/zugzug-specs), che il programma di installazione può scaricare da CurseForge.
