# Backend de Dataset Colaborativo (Supabase)

Arquitectura sin servidor propio (plan gratuito de **Supabase**) para recolectar las fotos que los usuarios decidan donar cuando recuperen conectividad Wi-Fi o datos.

## Flujo completo (Offline -> Validación -> Modelo v2)

```text
App Offline (SQLite) ──[Wi-Fi + Consentimiento]──> Supabase (Storage + review_status='pending')
                                                           │
                                               [Revisión humana / micólogo]
                                                           │
                                                           v
Colab Pro v2 <── ml_pipeline/sync_supabase_dataset.py <── review_status='approved'
```

## Cómo activarlo en 5 pasos al lanzar la app

1. Crea un proyecto gratuito en [Supabase](https://supabase.com/).
2. Abre **SQL Editor** y ejecuta [`supabase_schema.sql`](supabase_schema.sql).
3. Copia tu **Project URL** y tu **anon public key** (Settings -> API) y compila la app pasando las variables:
   ```bash
   flutter build apk --release --split-per-abi \
     --dart-define=SUPABASE_URL=https://TU_PROYECTO.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=TU_ANON_KEY
   ```
4. Revisa periódicamente los registros en **Table Editor -> `contributions`** y cambia `review_status` de `pending` a `approved` (corrigiendo `reviewer_species` si hace falta).
5. Antes de reentrenar en **Google Colab Pro**, descarga todas las fotos aprobadas ya ordenadas en carpetas por especie:
   ```bash
   set SUPABASE_URL=https://TU_PROYECTO.supabase.co
   set SUPABASE_SERVICE_KEY=TU_SERVICE_ROLE_KEY
   python ml_pipeline/sync_supabase_dataset.py --output-dir data/community_colombia
   ```
