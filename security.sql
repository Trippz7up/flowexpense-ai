-- STEP 1: check for duplicates and existing policies
select user_id, template_id, month_key, count(*) from monthly_items
where template_id is not null group by 1,2,3 having count(*) > 1;
select tablename, policyname, qual from pg_policies where tablename in ('monthly_items','recurring_templates');

-- STEP 2: run after reviewing step 1. Keeps one copy (paid first, then oldest).
begin;
delete from monthly_items where id in (select id from (
  select id, row_number() over (partition by user_id, template_id, month_key order by completed desc, created_at) n
  from monthly_items where template_id is not null) d where n > 1);
create unique index if not exists monthly_items_unique on monthly_items (user_id, template_id, month_key);
do $$ declare p record; t text; begin
  for p in select policyname, tablename from pg_policies where schemaname='public' and tablename in ('monthly_items','recurring_templates') loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
  foreach t in array array['monthly_items','recurring_templates'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('create policy owner_only on public.%I for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id)', t);
  end loop;
end $$;
commit;
