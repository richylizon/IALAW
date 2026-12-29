-- IALAW: shared Bolivian legal corpus, isolated from private user documents.

create table if not exists public.legal_sources (
  id uuid primary key default gen_random_uuid(),
  jurisdiction text not null default 'BO',
  source_type text not null check (
    source_type in (
      'constitution', 'code', 'law', 'decree',
      'regulation', 'jurisprudence', 'doctrine'
    )
  ),
  title text not null,
  citation text,
  norm_number text,
  court text,
  resolution_number text,
  decision_date date,
  valid_from date,
  valid_to date,
  official_url text,
  content_hash text,
  status text not null default 'active'
    check (status in ('active', 'superseded', 'draft', 'archived')),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (jurisdiction, content_hash)
);

create table if not exists public.legal_source_chunks (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references public.legal_sources(id) on delete cascade,
  chunk_index integer not null check (chunk_index >= 0),
  article text,
  heading text,
  chunk_text text not null,
  search_vector tsvector generated always as (
    to_tsvector('spanish', coalesce(chunk_text, ''))
  ) stored,
  created_at timestamptz not null default now(),
  unique (source_id, chunk_index)
);

create index if not exists legal_sources_type_status_idx
  on public.legal_sources (jurisdiction, source_type, status);

create index if not exists legal_sources_norm_number_idx
  on public.legal_sources (norm_number);

create index if not exists legal_sources_decision_date_idx
  on public.legal_sources (decision_date desc);

create index if not exists legal_source_chunks_search_idx
  on public.legal_source_chunks using gin (search_vector);

create index if not exists legal_source_chunks_source_idx
  on public.legal_source_chunks (source_id, chunk_index);

alter table public.legal_sources enable row level security;
alter table public.legal_source_chunks enable row level security;

revoke all on public.legal_sources from public, anon, authenticated;
revoke all on public.legal_source_chunks from public, anon, authenticated;

grant select, insert, update, delete
  on public.legal_sources to service_role;

grant select, insert, update, delete
  on public.legal_source_chunks to service_role;

-- Search the shared Bolivian legal corpus using PostgreSQL full-text search.
create or replace function public.search_legal_corpus(
  p_query text,
  p_limit integer default 10,
  p_source_type text default null
)
returns table (
  source_id uuid,
  chunk_id uuid,
  title text,
  citation text,
  source_type text,
  norm_number text,
  court text,
  resolution_number text,
  decision_date date,
  article text,
  heading text,
  chunk_text text,
  rank real
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    s.id,
    c.id,
    s.title,
    s.citation,
    s.source_type,
    s.norm_number,
    s.court,
    s.resolution_number,
    s.decision_date,
    c.article,
    c.heading,
    c.chunk_text,
    ts_rank_cd(c.search_vector, websearch_to_tsquery('spanish', p_query))::real
  from public.legal_source_chunks c
  join public.legal_sources s on s.id = c.source_id
  where s.jurisdiction = 'BO'
    and s.status = 'active'
    and (p_source_type is null or s.source_type = p_source_type)
    and c.search_vector @@ websearch_to_tsquery('spanish', p_query)
  order by 13 desc, s.decision_date desc nulls last
  limit least(greatest(coalesce(p_limit, 10), 1), 50);
$$;

revoke all on function public.search_legal_corpus(text, integer, text)
  from public, anon, authenticated;

grant execute on function public.search_legal_corpus(text, integer, text)
  to service_role;
