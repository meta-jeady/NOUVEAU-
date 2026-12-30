# XB TUNNEL 🇨🇲 v2.3.8+1

Application client VPN Android (Flutter + `flutter_v2ray` / Xray-core) accompagnée de son panneau compagnon Web (React + Vite + Firebase Firestore).

- **Éditeur** : kcorp tech OPS
- **Version** : `2.3.8+1`
- **SDK Dart** : `>=3.1.0 <4.0.0`
- **Flutter CI** : `3.35.4` (stable), Java `17`
- **Moteur VPN** : `flutter_v2ray ^1.0.10` (protocoles supportés selon le profil importé et le serveur de l'utilisateur : **VLESS**, **VMess**, **Trojan**, **VLESS WebSocket Proxy -> Target**)

> **Note importante** : L'application ne fournit ni accès Internet gratuit, ni contournement d'offre opérateur, ni serveurs privés intégrés. L'utilisateur importe ou active uniquement ses propres configurations autorisées. Les modes non implémentés par un moteur réel (SlowDNS, SSH autonome, UDP brut) ne sont pas annoncés comme actifs.

---

## Fonctionnalités conservées

- Connexion / Déconnexion reliée au service VPN Android réel (machine à états : `idle`, `requestingPermission`, `connecting`, `connected`, `reconnecting`, `stopping`, `error`).
- Import, validation (taille max 64 Ko, ports `1..65535`, IPv6) et export de profils compatibles (URI `vless://`, `vmess://`, `trojan://`, `vless-proxy://`, JSON Xray, liens legacy `orange://config/...`).
- Paramètres réseau persistants : DNS configurable (`1.1.1.1`, `8.8.8.8`, `9.9.9.9`), reconnexion automatique avec backoff plafonné, Kill Switch, blocage UDP 443 (QUIC) configurable, Split Tunneling.
- Relais Hotspot local, compteurs et statistiques basés sur les données du moteur, suivi de quotas, alertes 100 Mo / 200 Mo et rappels d'expiration.
- Journaux techniques avec masquage des données sensibles (Host, Path, UUID, mots de passe, tokens, payload, clés API).
- Annonces diffusées (`public/broadcast.json`) et détection de mises à jour (`public/app-update.json`).

---

## Vérification & Sécurité

Voir **[AUDIT_REPORT.md](AUDIT_REPORT.md)** pour :
- l'inventaire des fichiers et la table complète des corrections (points A à F) ;
- les limites connues et la feuille de route de migration (Android Keystore, validation serveur, restriction de clé API Firebase).

---

## Compilation & Tests

### Panneau Web (React + Vite)
```bash
npm install
npm run build
npm run lint
```

### Application Android (Flutter)
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm,android-arm64
```

Le workflow GitHub Actions **`.github/workflows/build.yml`** exécute automatiquement `flutter analyze`, `flutter test`, la génération des APKs (universel, `arm64-v8a`, `armeabi-v7a`) et la vérification des bibliothèques natives `.so` et signatures.
Pour éviter les erreurs *« Application non installée »* lors des mises à jour, configurez les secrets GitHub : `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

---

## Diffusion de notifications (`public/broadcast.json`)

Utilisez le workflow GitHub Actions **Envoyer une notification** (`.github/workflows/send-broadcast.yml`) qui sérialise `public/broadcast.json` proprement via Python (sans injection shell) et pousse la mise à jour sur `main`.
