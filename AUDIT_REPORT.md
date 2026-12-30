# Rapport d'Audit & Reconstruction — XB TUNNEL 🇨🇲 (v2.3.8+1)

> **Important (limites d'environnement)** : Cet environnement héberge Node.js/Vite mais **ne contient pas Flutter, Dart, Java ni Gradle**. Les commandes `flutter pub get`, `flutter analyze`, `flutter test` et `flutter build apk --release` doivent donc être exécutées dans GitHub Actions (`.github/workflows/build.yml`) ou sur une machine équipée de Flutter 3.35.4 / Java 17. Aucun test sur appareil Android physique n'a été simulé.

## 1. Inventaire synthétique du dépôt

- **Application Flutter / Android** : `pubspec.yaml`, `lib/main.dart`, `lib/vless_ws_proxy_service.dart`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/drawable/ic_stat_shield.xml`, `android/app/src/main/res/values/colors.xml`, `assets/*`, `test/vless_ws_proxy_config_test.dart`.
- **Panneau Web / Compagnon (React + Vite)** : `package.json`, `index.html`, `src/App.tsx`, `src/components/{ElectricConnectButton,ErrorBoundary,SettingsModal,VpsAdminPanel}.tsx`, `src/services/vlessWsProxyService.ts`, `src/utils/vless.ts`, `src/firebase.ts`.
- **Firebase & CI** : `firebase-applet-config.json`, `firebase-blueprint.json`, `firestore.rules`, `firestore.rules.test.ts`, `security_spec.md`, `.github/workflows/build.yml`, `.github/workflows/send-broadcast.yml`.
- **Mises à jour & annonces** : `public/app-update.json`, `public/broadcast.json`.
- **Élément retiré à la demande explicite** : fonctionnalité **Cinéma** (`src/components/CinemaHub.tsx`, `lib/cinema_page.dart`, `public/movies.json`, dépendance `video_player`, boutons desktop/mobile web et barre inférieure Flutter, ainsi que les règles/schémas `/movies` de `firestore.rules` et `firebase-blueprint.json`).

> **Note dépôt GitHub** : les fichiers `android/build.gradle(.kts)`, `android/app/build.gradle(.kts)`, `android/settings.gradle(.kts)` et `android/gradle/wrapper/gradle-wrapper.properties` ne sont pas versionnés dans ce workspace : ils sont régénérés et patchés dynamiquement par `.github/workflows/build.yml` (`flutter create . --platforms=android`).

## 2. Tableau d'audit (Points A–F + Sécurité / CI)

| Fichier | Problème identifié | Gravité | Correction appliquée | Test nécessaire |
| --- | --- | --- | --- | --- |
| `src/App.tsx`, `lib/main.dart`, `pubspec.yaml`, `firestore.rules`, `firebase-blueprint.json` | Bouton/module Cinéma à retirer | Demandé | Supprimé intégralement (code, fichiers, règles `/movies`, dépendance `video_player`). | `npm run build`, `npm run lint`, `flutter analyze`. |
| `lib/main.dart` — **Point A** `buildFinalConfig()` | Le JSON brut commençant par `{` était retourné immédiatement sans validation de syntaxe, ni vérification de `outbounds`, ni taille maximale, ni lecture du port HTTP local. | Haute | Validation `<= 64 Ko`, `jsonDecode`, vérification `Map` + `outbounds` non vide, détection `_activeHttpPort`, ajout DNS uniquement si absent tout en préservant intégralement la config utilisateur. | Importer un JSON valide, JSON invalide, JSON sans `outbounds`, JSON > 64 Ko. |
| `lib/main.dart`, `lib/vless_ws_proxy_service.dart` — **Point B** UDP/QUIC 443 | Blocage `udp:443` codé en dur sans réglage utilisateur ni documentation. | Moyenne | Option `blockUdp443` (activée par défaut pour compatibilité) ajoutée dans `SettingsPage`, `SharedPreferences`, `_applyXraySpeedOptimizations()` et `buildLocalXrayConfig()`. | Tester avec `blockUdp443` activé et désactivé (`test/vless_ws_proxy_config_test.dart`). |
| `lib/main.dart` — **Point C** Health check | `_verifyTunnelConnectivity()` et `_runSingleV2RayHealthCheck()` utilisaient `http.get()` sans passer explicitement par le proxy local du tunnel (`127.0.0.1:$_activeHttpPort`). | Haute | Ajout de `_probeTunnelHttpLatency()` avec `HttpClient.findProxy = PROXY 127.0.0.1:$_activeHttpPort` et logs distinguant état du service VPN vs Internet via tunnel. | Vérifier en Wi-Fi, 4G/5G et bascule Wi-Fi ↔ mobile sur appareil réel. |
| `lib/vless_ws_proxy_service.dart` — **Point D** Relais VLESS WS & TLS | `onBadCertificate: (_) => true` inconditionnel (validation TLS désactivée) + valeurs par défaut opérateur codées en dur (`157.240.196.32:8080`, `alt13.yt3.ggpht.com`, UUID factice, payload `@qaysarshansez`). | Critique | Validation TLS **activée par défaut** (`allowInsecureTls = false`, opt-in uniquement via `allowInsecure=1`). Suppression des défauts opérateur codés en dur. Limite de taille payload (`8 Ko`) et URI (`64 Ko`). Conservation du rejet immédiat HTTP 301/302/403/407 et du nettoyage complet dans `stop()`. | Tester `RawSecureSocket` avec certificat valide et auto-signé, plus test de charge 30 min / 2 h sur appareil Android. |
| `lib/main.dart` — **Point E** Chiffrement statique & logs | `_customKey` et `_customIV` AES sont codés en dur dans l'APK. `addLog()` ne masquait pas les UUID complets, mots de passe, tokens, clés `AIza...` ni payloads, et ne vérifiait pas `mounted` avant `setState`. | Haute | `addLog()` masque désormais UUID, `password/passwd/token/payload/key/secret`, `Path=` et `AIza...`, et vérifie `mounted`. `_customKey`/`_customIV` sont conservés **temporairement** pour ne pas casser les liens `orange://config/...` déjà distribués, et marqués explicitement comme *obfuscation legacy non cryptographique*. | Vérifier la journalisation avec des secrets factices + planifier la migration vers Android Keystore (`flutter_secure_storage`) et validation serveur. |
| `lib/main.dart` — Machine à états & stabilité | Pas d'enum d'état explicite, `toggle()` non protégé contre un double arrêt simultané, backoff plafonné à 5 s, `allowInsecure` activé automatiquement si `sni != server`. | Moyenne | Ajout de `enum VpnConnectionPhase` (`idle`, `requestingPermission`, `connecting`, `connected`, `reconnecting`, `stopping`, `error`), getter `vpnPhase`, garde `_stoppingInFlight` idempotente, backoff progressif plafonné à `30 s`, validation port `1..65535`, `allowInsecure` strictement opt-in. | Double appui rapide sur Connecter/Arrêter, permission VPN refusée, reconnexion serveur. |
| `src/utils/vless.ts`, `src/services/vlessWsProxyService.ts` — **Point F** Config opérateur & TLS web | Même défaut `allowInsecure` automatique si `sni != server` et mêmes IP/SNI/UUID/payload opérateur codés en dur. | Haute | Défauts neutralisés (vides / template standard `CONNECT [host_port] HTTP/1.1`), `allowInsecure` strictement opt-in, limite payload `8 Ko`. | `npm run build` et `npm run lint`. |
| `.github/workflows/send-broadcast.yml` | Interpolation directe `${{ github.event.inputs.* }}` dans un heredoc Bash et `git commit -m` (risque d'injection shell et JSON cassé). | Haute | Passage par variables d'environnement (`env:`) et sérialisation JSON sûre via `python3 json.dumps()` + vérification schéma `http(s)://` sur `actionUrl`. | Déclencher `workflow_dispatch` avec guillemets/caractères spéciaux. |
| `.github/workflows/build.yml` | Absence de `flutter analyze` et `flutter test` avant `flutter build apk --release`. | Moyenne | Ajout de l'étape `flutter analyze --no-fatal-infos && flutter test` avant compilation release. | Exécuter le workflow sur GitHub Actions. |

## 3. Points restants & recommandations critiques

1. **Secrets & migration de chiffrement (`_customKey` / `_customIV`)** : ne jamais considérer ces constantes comme une protection cryptographique. Pour les futures versions :
   - Stocker les secrets locaux via **Android Keystore** (`flutter_secure_storage`).
   - Déplacer toute autorité d'activation/expiration/quota payant côté serveur (Cloud Functions / backend signé), le client mobile ne devant pas être considéré comme autorité finale.
2. **Clé API Firebase web (`_panelApiKey` / `firebase-applet-config.json`)** : les clés API Firebase publiques ne sont pas des mots de passe, mais vous devez :
   - Restreindre la clé API dans Google Cloud Console (nom de package Android + empreinte SHA-1/SHA-256 + origines HTTP web).
   - Déployer `firestore.rules` (notre tentative de déploiement automatique a retourné une erreur de permissions `The caller does not have permission`).
   - Revoir en particulier l'accès `get` et la mise à jour `consumedBytes` par simple motif `OR-/XV-` dans `/vpn_clients/{clientId}` (sans Firebase Auth côté APK).
3. **AndroidManifest (`android:usesCleartextTraffic="true"`)** : présent actuellement pour compatibilité avec les sondes HTTP (`connectivitycheck.gstatic.com/generate_204`) et relais local `127.0.0.1`. Préférer une `network_security_config.xml` limitant le trafic en clair à `127.0.0.1` une fois les URLs de santé passées en HTTPS.
4. **Keystore de signature APK** : vérifier que les 4 secrets GitHub (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEYSTORE_ALIAS`, `ANDROID_KEYSTORE_PASSWORD`) sont définis dans le dépôt pour éviter le fallback en signature debug.
5. **Moteur VPN & fichiers Gradle** : `flutter_v2ray ^1.0.10` reste le moteur natif unique (aucun deuxième moteur concurrent ajouté). Si vous souhaitez versionner `android/app/build.gradle.kts`, `android/build.gradle.kts`, `android/settings.gradle.kts` et `gradle-wrapper.properties` de manière fixe, générez-les depuis le dépôt avec `flutter create . --platforms=android` (Flutter 3.35.4).

## 4. Commandes de compilation et de vérification

```bash
# Web compagnon (exécuté et vérifié dans ce workspace)
npm run build
npm run lint

# Application Flutter Android (à exécuter sur votre machine ou GitHub Actions)
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm,android-arm64
```
