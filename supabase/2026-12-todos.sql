-- =====================================================================
-- Sky Team Ife - a to-do list for everyone
--
-- Every signed-in person has their own list on their dashboard. Only the
-- owner can see or change their items. Safe to run twice.
-- =====================================================================
begin;

create table if not exists todos (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null default auth.uid() references profiles(id) on delete cascade,
  text       text not null check (length(trim(text)) between 1 and 300),
  done       boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists todos_owner_idx on todos(owner_id, done, created_at desc);

alter table todos enable row level security;
drop policy if exists todos_own on todos;
create policy todos_own on todos for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

commit;
