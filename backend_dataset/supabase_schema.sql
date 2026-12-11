-- Schema para recoleccion colaborativa de fotos de campo (FungiColombia v2)
-- Ejecutar en Supabase -> SQL Editor

create table if not exists public.contributions (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  predicted_species text not null,
  confirmed_species text not null,
  confidence double precision not null,
  is_unknown boolean not null default false,
  biosecurity_alert boolean not null default false,
  latitude double precision,
  longitude double precision,
  storage_path text not null,
  review_status text not null default 'pending' check (review_status in ('pending', 'approved', 'rejected')),
  reviewer_species text,
  app_version text not null default '1.0.0'
);

alter table public.contributions enable row level security;

-- Permite que la app suba observaciones anonimas sin leer datos de otros usuarios
create policy "Allow anonymous inserts"
on public.contributions
for insert
to anon
with check (review_status = 'pending');

-- Bucket para las fotografias (privado por defecto; solo servicio/admin las descarga para entrenar)
insert into storage.buckets (id, name, public)
values ('fungi-contributions', 'fungi-contributions', false)
on conflict (id) do nothing;

create policy "Allow anonymous contribution uploads"
on storage.objects
for insert
to anon
with check (bucket_id = 'fungi-contributions');
