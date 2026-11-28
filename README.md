# All For One!

Interfaccia completa per **World of Warcraft Forever** (client 1.60, Interface 16001).

- barre delle spell a esagono, menu a icone, borse unite, barra XP e barra info da parte a parte
- quest tracker con distanze e **freccia GPS** verso obiettivi, PNG e segnalini della mappa
- due stili: **A** (interfaccia completa) e **B** (grafica di Blizzard, archi di vita e mana attorno al personaggio)
- griglia con calamita per spostare ogni pezzo (`/afo unlock`, oppure Shift + trascina)
- assistente professioni, guida "cosa fare adesso", minaccia, testo di combattimento

## Installazione

1. Scarica lo zip dell'ultima versione da **[Releases](../../releases/latest)**.
2. Estrailo in `World of Warcraft\_forever_\Interface\AddOns\` (deve risultare la cartella `AllForOne`).
3. Apri `AllForOne\_installa` e fai doppio click su **Configura All For One.cmd**.
   Ti chiede una chiave API di CurseForge (gratuita, personale: <https://console.curseforge.com/>),
   scarica gli add-on che servono (Questie, BugSack, Pawn ...) nelle versioni per Forever
   e imposta l'aggiornamento automatico: all'accesso a Windows e ogni giorno alle 18
   aggiorna sia quegli add-on sia **All For One stesso** dalle release di questo repository.
4. Riapri WoW Forever.

## In gioco

| comando | cosa fa |
|---|---|
| `/afo` | elenco dei comandi |
| `/afo opzioni` | impostazioni |
| `/afo unlock` / `/afo lock` | sposta le parti dell'interfaccia |
| `/afo versione a` / `/afo versione b` | cambia stile (poi `/reload`) |
| `/afo console` | rimette tutto al posto di partenza |

## Crediti

- Font Barlow e Marcellus SC: SIL Open Font License (`Media/Fonts`).
- Icone del menu: [Lucide](https://lucide.dev), licenza ISC (`Media/Icons/LICENSE-Lucide.txt`).
- Dati di missioni e PNG: [Questie](https://github.com/Questie/Questie), che va installato a parte (lo fa il configuratore).
