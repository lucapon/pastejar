# PasteJar

App per la barra dei menu di macOS che conserva la cronologia degli appunti.

## Uso

- **⇧⌘V** (modificabile nelle impostazioni) apre il popup con l'anteprima di ciò che stai per incollare.
- **Scrivi** per cercare (maiuscole e accenti non contano); **esc** svuota la ricerca, poi chiude.
- **↑ / ↓** (o ripremendo la scorciatoia) ti sposti tra gli elementi, **⏎** incolla, **⌘1–9** incolla direttamente l'elemento n.
- **⇧⏎** incolla il testo senza formattazione (niente font, colori o link). Se nelle impostazioni hai scelto di incollare sempre come testo semplice, ⇧⏎ fa il contrario e mantiene la formattazione.
- **⇥** (o **⌘-clic**, o **⇧↑↓**) aggiunge/toglie l'elemento dalla selezione multipla, **⌘A** seleziona/deseleziona tutti quelli visibili: incollandoli vengono uniti nell'ordine in cui li hai scelti (testi con il separatore scelto nelle impostazioni, file insieme, contenuti misti uno dopo l'altro).
- **⌘P** (o clic sulla puntina a destra della riga) fissa/sblocca l'elemento: i fissati stanno in cima, non vengono mai cancellati (né dal limite né da "Svuota") e restano salvati anche dopo la chiusura dell'app.
- **⌘⌫** rimuove l'elemento.
- Con un'immagine selezionata: **⌘S** la salva nella cartella scelta nelle impostazioni, **⇧⌘S** ti chiede dove salvarla.

Dal menu dell'icona nella barra in alto puoi **sospendere e riprendere la registrazione**: mentre è sospesa l'icona appare attenuata e ciò che copi non viene salvato (lo stato resta anche dopo un riavvio).

La cronologia resta solo in memoria e si perde quando chiudi l'app (tranne gli elementi fissati, salvati in `~/Library/Application Support/PasteJar/pinned.plist`). Non vengono salvate le password copiate dai password manager.

## Impostazioni

Dall'icona nella barra in alto → **Impostazioni…** (⌘,), oppure riaprendo l'app mentre è già avviata. Sono divise in sezioni, elencate nella barra laterale:

- **Generale**: apertura al login, scorciatoia per aprire il popup (deve contenere ⌘, ⌥ o ⌃), stato del permesso Accessibilità
- **Cronologia**: numero di elementi da conservare (20–500, predefinito 50), svuotamento della cronologia, pulizia automatica (elimina gli elementi non usati da un tempo a scelta, da 1 ora a 30 giorni, e/o svuota la cronologia quando blocchi il Mac; disattivata di default, i fissati non vengono mai eliminati), app escluse (ciò che copi mentre sono in primo piano non viene salvato)
- **Incolla**: incolla sempre come testo semplice, separatore usato quando incolli più elementi (a capo, riga vuota, spazio, nessuno)
- **Immagini**: cartella (predefinita `~/Pictures/PasteJar`) e formato (PNG/JPEG) per il salvataggio

## Build

```sh
./build.sh          # crea build/PasteJar.app
./build.sh install  # la copia in ~/Applications e la avvia
```

La versione si trova in `Resources/Info.plist` (`CFBundleShortVersionString`) e le novità di ogni versione in `CHANGELOG.md`. La versione è mostrata in fondo alla barra laterale delle impostazioni.

L'icona (`Resources/AppIcon.icns`) è disegnata da `scripts/make-icon.swift`: per rigenerarla dopo una modifica lancia `swift scripts/make-icon.swift`.

Per incollare in automatico serve il permesso **Accessibilità** (Impostazioni di Sistema → Privacy e sicurezza → Accessibilità). Senza permesso l'elemento viene solo copiato negli appunti e lo incolli tu con ⌘V.

La firma è ad-hoc ma con un requisito legato al bundle identifier (`com.local.PasteJar`), così il permesso resta valido anche dopo una ricompilazione. Se hai concesso il permesso a una build precedente e non funziona, azzeralo con `tccutil reset Accessibility com.local.PasteJar` e concedilo di nuovo. In alternativa puoi firmare con un tuo certificato: `CODESIGN_IDENTITY="Nome certificato" ./build.sh install`.
