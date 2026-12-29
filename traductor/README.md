# Traductor d'estadístiques (projecte futur)

Aquesta carpeta guarda la feina del traductor d'estadístiques ACB ↔ Euroliga, que serà un
projecte a part un cop acabat Twin Twin (D33). No forma part de Twin Twin.

- `12_traductor_mvp.R`: traductor MVP (regressió amb interval de predicció del 80%; D29-D32).
  Escriu la taula `traduccions` a la base de dades i fa servir la taula `parells`,
  que va escriure la versió d'`analysis/06_twins.R` anterior a la D37 (temporada 2025-26).
- `13_informe_traductor.qmd`: informe de resultats (temporada 2025-26).

S'executen des de l'arrel del repositori, com la resta d'scripts.
