<p align="center"><img src="immagini/Icona-LampoShare.png" width="128" alt="Icona LampoShare"></p>
<h1 align="center">LampoShare™</h1>
<p align="center">Invia e ricevi file tra il PC Windows e iPhone, iPad e Mac, senza cavi.</p>

<p align="center">
<a href="https://github.com/SavioAthos/app-windows/raw/main/LampoShare/download/LampoShare-Setup-1.0.1.zip"><b>⬇ Scarica la versione 1.0.1</b></a>
</p>

## Anteprime

| Condividi | iPhone e iPad |
|---|---|
| ![Schermata Condividi](immagini/Anteprima-Condividi.png) | ![Schermata con il codice QR per iPhone](immagini/Anteprima-iPhone-QR.png) |

| Impostazioni | La pagina sull'iPhone |
|---|---|
| ![Impostazioni](immagini/Anteprima-Impostazioni.png) | <img src="immagini/Anteprima-pagina-iPhone.png" width="260" alt="Pagina web sull'iPhone"> |

## Cosa fa

**Dall'iPhone o iPad al PC, senza installare nulla**
1. Apri LampoShare e vai in *iPhone e iPad*.
2. Sull'iPhone apri la Fotocamera, inquadra il codice QR e tocca il link.
3. In Safari tocca *Scegli foto, video o file*. I file arrivano in `Download\LampoShare`
   (la cartella si cambia nelle Impostazioni). Puoi inviare anche testo e link, che compaiono sul PC con il pulsante *Copia*.

**Dal PC all'iPhone o iPad**
- Senza app: in *iPhone e iPad* aggiungi i file e sull'iPhone toccali in *Ricevi dal PC* (finiscono nell'app File, cartella Download).
- Con l'app gratuita LocalSend (App Store): il dispositivo compare in *Condividi* e basta trascinare i file sul suo cerchio.

**Mac**
- Via Wi-Fi: come sopra, con la pagina QR in Safari oppure LocalSend per Mac.
- Via Bluetooth: attiva *Condivisione Bluetooth* sul Mac, associalo al PC e usa *Bluetooth → Invia file…*.

## Note oneste

- Il vero AirDrop usa una tecnologia Wi-Fi riservata di Apple (AWDL) che le schede Wi-Fi dei PC non hanno:
  nessun programma per Windows può comparire nel pannello AirDrop. LampoShare ottiene lo stesso risultato con il Wi-Fi di casa e standard aperti.
- PC e iPhone devono essere sulla stessa rete. Senza router, attiva l'Hotspot personale dell'iPhone e collega il PC.

## Sicurezza

I file viaggiano solo nella rete locale, senza passare da server su Internet. La pagina web è protetta
da un codice contenuto nel QR (rigenerabile nelle Impostazioni); LocalSend usa connessioni cifrate HTTPS.

## Requisiti

Windows 10 (1809 o successivo) o Windows 11, 64-bit. Bluetooth facoltativo.

## Sostieni LampoShare

In fondo alla finestra trovi il pulsante **Dona con PayPal**, oppure:

[![Dona con PayPal](https://img.shields.io/badge/Dona%20con-PayPal-ffc439?logo=paypal&logoColor=003087&style=for-the-badge)](https://www.paypal.com/donate?business=saviopatruno%40gmail.com&currency_code=EUR&item_name=Sostieni%20LampoShare)

---

Librerie: protocollo LocalSend (MIT), QRCoder (MIT), .NET 8 (MIT).
Apple, iPhone, iPad, Mac e AirDrop sono marchi di Apple Inc.; LampoShare non è affiliato ad Apple Inc. né a LocalSend.
© 2026 Savio Patruno. [Licenza](../LICENZA.md) · [Torna a tutte le app](../README.md)
