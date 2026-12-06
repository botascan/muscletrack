# CLI fixture databases

Synthetic databases in the command-line app's format, for the CLI import tests (F22). They
contain no real data.

```sh
python3 -I ios/Fixtures/make_cli_fixtures.py
```

The script writes into `ios/Packages/GainData/Tests/GainDataTests/Resources/`:

| File | Schema | `user_version` |
|---|---|---|
| `cli-v1.db` | exactly `SCHEMA` from `muscletrack/db.py` | 1 |
| `cli-v0.db` | the same, but `log_entries` has no `food_name`/`unit_name` (before `_migrate`) | 0 |

Both hold the same content: the 16 seed foods and 5 seed meals from `muscletrack/seed.py`, one
custom food ("Protein shake (homemade)"), 410 log entries over 2026-10-01 to 2026-11-09 (35
days with entries, 5 empty), one entry whose food was deleted (`food_id` NULL; v1 keeps its
name, v0 cannot), 20 weigh-ins on alternate days, and non-default targets (calories
3000/2900/3300, protein 150/140/165, fat 90/75/105).

The script reads the schema and seed data from the CLI sources with `ast` without running them,
needs only the standard library, and produces identical files on every run. It stops if
`db.py` moves past schema version 1; update the fixtures and the importer together then.
