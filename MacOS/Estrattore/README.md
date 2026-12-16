# Estrattore per macOS

**Created by Savio™**

[![Dona con PayPal](https://img.shields.io/badge/Dona%20con-PayPal-ffc439?logo=paypal&logoColor=003087&style=for-the-badge)](https://www.paypal.com/donate/?business=saviopatruno%40gmail.com&currency_code=EUR&item_name=Estrattore)

Nell'app il pulsante **Dona con PayPal** si trova nella barra in fondo alla finestra, nella finestra *Informazioni* e nel menu *Estrattore*.

App nativa SwiftUI per estrarre i principali archivi compressi, con riparazione automatica tramite file **.rev** (volumi di recupero RAR), **PAR2** e recovery record. Gira su Mac **Intel** e **Apple Silicon** (binario universale).

> Compilato e avviato con successo su macOS 26 (Intel, Swift 6.3, Command Line Tools): binario universale x86_64 + arm64.

## Funzioni

- **Formati**: ZIP, RAR (v4/v5, multivolume `.partN.rar` e `.r00`), 7Z, TAR, TAR.GZ/BZ2/XZ/ZST, GZ, BZ2, XZ, ZST, LZ/LZMA, ISO, CAB, archivi divisi `.001`, CBZ/CBR e tutti gli altri formati letti da 7-Zip.
- **Drag & drop** di file e cartelle (le cartelle vengono scansionate fino a 3 livelli), pulsanti **Scegli file** / **Scegli cartella**, "Apri con…" dal Finder.
- **Destinazione**: a ogni attività l'app propone una cartella nuova col nome dell'archivio (accanto all'archivio, in Download o in una cartella fissa) e ti chiede dove estrarre. Puoi cambiare nome e posizione; la cartella viene creata quando confermi. Con più archivi puoi applicare la scelta a tutti.
- **Riparazione automatica**: riconosce volumi mancanti o vuoti e, se l'estrazione segnala dati corrotti, seleziona da solo i file `.rev`/`.par2` dello stesso archivio e ripara prima di riprovare:
  1. `par2 r` con i file PAR2
  2. `rar rc` con i volumi `.rev` (ricostruisce i volumi RAR mancanti o danneggiati)
  3. `rar r` con il recovery record interno (archivi a volume singolo)
- **Monitor** in tempo reale di CPU (totale e per core), GPU e RAM, con grafici.
- **Verifica CRC32 sulla GPU (Metal)** dei file estratti.
- **Interfaccia in vetro**: Liquid Glass su macOS 26 Tahoe (se compilata con Xcode 26), materiali traslucidi su macOS 13–15. Temi: Aurora, Oceano, Tramonto, Foresta, Lavanda, Grafite, Vetro puro; modalità chiara/scura.
- **Impostazioni** (⌘,): Generale, Temi, Motori (quali programmi sono installati), **Informazioni**. Anche dal menu *Estrattore → Informazioni su Estrattore*.
- Password: richiesta solo se l'archivio è protetto.

## Cosa fa davvero la GPU

La decompressione (LZMA, RAR, Deflate…) è un processo sequenziale: ogni byte dipende dai precedenti, quindi nessun estrattore la esegue sulla GPU. Estrattore usa la GPU dove serve davvero: divide ogni file estratto in blocchi da 16 KB, calcola in parallelo il CRC32 di ogni blocco su migliaia di thread Metal e poi li combina, confrontando il risultato col CRC memorizzato nell'archivio (ZIP, 7Z, RAR4, CAB). Il monitor mostra l'uso della GPU di tutto il sistema e quando Estrattore la sta usando.

## Compilare

Requisiti: macOS 13 o successivo, Xcode 15+ (Xcode 26 per l'effetto Liquid Glass) oppure i Command Line Tools.

```bash
cd MacOS/Estrattore
./scripts/build_app.sh
```

Il risultato è `build/Estrattore.app` (universale arm64 + x86_64) e `build/Estrattore-1.0.0-universal.zip`. Lo script:
1. compila separatamente per arm64 e x86_64 e unisce i binari con `lipo`;
2. genera l'icona;
3. scarica 7-Zip (7zz) e RAR/UnRAR ufficiali e li mette in `Contents/Resources/bin` (versioni universali);
4. firma l'app ad-hoc.

Per non scaricare i motori (usare quelli di Homebrew): `SKIP_TOOLS=1 ./scripts/build_app.sh`.

Per sviluppare: `swift run` oppure apri `Package.swift` con Xcode.

### Primo avvio

L'app non è notarizzata: la prima volta fai **clic destro → Apri**, oppure:

```bash
xattr -cr /Applications/Estrattore.app
```

### Motori esterni

| Programma | Uso | Se manca |
|---|---|---|
| 7zz (7-Zip) | motore principale | `brew install sevenzip` |
| unrar | RAR | `brew install --cask rar` |
| rar | file `.rev` e recovery record | `brew install --cask rar` |
| par2 | file `.par2` | `brew install par2` |
| bsdtar, ditto, gzip, bzip2 | già inclusi in macOS | — |

Senza 7-Zip l'app funziona comunque con gli strumenti di sistema per ZIP, TAR e GZ. La sezione **Impostazioni → Motori** mostra cosa è stato trovato.

**Licenze**: 7-Zip è LGPL; UnRAR è freeware ridistribuibile; **RAR è shareware** (40 giorni di prova, poi licenza RARLAB). La ricostruzione dai file `.rev` richiede il programma `rar`: nessun programma libero sa farla.

## Struttura

```
Package.swift
Resources/Info.plist
scripts/build_app.sh, fetch_tools.sh, make_icon.sh
Sources/Estrattore/
  App/      EstrattoreApp, AppStore (coda e destinazioni), Preferences
  Model/    ArchiveKind, ArchiveScanner (formati, volumi, .rev, .par2), ArchiveTask
  Engine/   ExtractionEngine, RecoveryManager, ProcessRunner, ToolLocator
  GPU/      GPUChecksum (shader Metal), CRC32
  Monitor/  SystemMonitor (CPU mach, RAM vm_statistics64, GPU IOAccelerator)
  UI/       ContentView, DestinationSheet, TaskRowView, MonitorPanel, SettingsView, AboutView, Theme
```
