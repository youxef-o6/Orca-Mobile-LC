# Orca-Mobile-LC

Privater iPhone-Build für LiveContainer. Der [Workflow](../../actions/workflows/orca-lc.yml) enthält das vollständige Integrationsskript und die Tests. Die Quellen werden für jeden Build frisch geladen.

## IPA erstellen

Unter **Actions → Orca LC iPhone → Run workflow** den Branch main wählen. Der manuelle Lauf verwendet immer OrcaSlicer 2.5.5. GitHub kann bei privaten Repositories für Runner-Minuten Kosten berechnen. Vor dem Start Kontingent und Ausgabensperre prüfen.

Ein erfolgreicher Lauf liefert unter **Artifacts** das ZIP Orca-LC-2.5.5 mit der IPA und SHA256SUMS. Das ZIP in Dateien entpacken und die IPA über das Plus in LiveContainer hinzufügen. Die eigene Bundle-ID io.github.orcamobilelc.slicer ermöglicht eine separate Installation. Die vorhandene App und ihren Container behalten. Der neue Container übernimmt weder die Anmeldung noch bestehende Benutzerdaten automatisch.

## Was eingebaut ist

- [Mobile-Quellstand](https://github.com/angelo-hub/orcaslicer/tree/27e37d759cad2987abee6a76a63b47e1e26c177b) mit iOS-Anpassungen für den [2.5.5-Kern](https://github.com/OrcaSlicer/OrcaSlicer/tree/3c88cf761ea11187b6b7fb48b2e0dd85ddf8a49a). Die Desktop-Oberfläche und die optionale Python-Plugin-Laufzeit bleiben aus. Die App-Erweiterungen werden beim Verpacken weggelassen.
- Lokaler Druckerkatalog. Creality und OrcaFilamentLibrary einschließlich S1 Plus und S1 Pro sind eingebettet. Andere Hersteller können Internetzugriff benötigen.
- Das zusätzliche Profil **Creality Ender-3 S1 Pro Klipper LC 0.4 nozzle** ist für 220 × 220 × 270 mm vorgesehen. Z-Offset und Pressure Advance kommen aus Klipper. Die Plus-Profile sind Herstellerprofile. Vor dem ersten Druck Firmware, Düse, Verfahrgrenzen, Startcode und Vorschau prüfen.
- Lokale Einstellungen liegen im Datenverzeichnis der eigenen App. Die Sync-Sperre wird auch nach vorzeitiger Rückkehr aufgehoben. Fehlende Basisprofile werden gemeldet.

## Neue Versionen

Für die wöchentliche Prüfung montags um 06:21 UTC die Repository-Variable LC_AUTO_BUILD auf true setzen. Das startet bei neuen stabilen Versionen einen Buildversuch, sofern kein entsprechendes Artefakt mehr gelistet ist. Eine neue Hauptversion kann Anpassungen erfordern. Es wird kein öffentliches Release erstellt.

## Prüfung

Lokale Tests verwenden simulierte iOS-Dateizugriffe und Cloud-Antworten. Nach dem Build bitte die Versionsanzeige, beide Druckermodelle im Flugmodus, das Speichern eines Druckers über einen Neustart hinweg und die Synchronisierung mit einem Testprofil prüfen. Ein erfolgreicher Build belegt keine Kompatibilität mit einer bestimmten LiveContainer-Version.

Lizenz der Anpassungen und der OrcaSlicer-Basis ist AGPL-3.0 oder später, vorbehaltlich der jeweiligen Lizenz einzelner Komponenten. Bei Weitergabe die zugehörigen Quellen und Lizenzhinweise mitliefern.
