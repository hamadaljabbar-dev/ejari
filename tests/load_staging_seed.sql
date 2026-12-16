-- RUN ONLY in the isolated Supabase branch named load-test-10k.
-- These rows are synthetic public listing fixtures; never run on production.
insert into public.props(id, owner_id, data)
select (9900000000 + g)::text,
       null,
       jsonb_build_object(
         'id', 9900000000 + g,
         'owner', '07700000001',
         'phone', '07700000001',
         'title', 'Synthetic load listing ' || g,
         'city', 'Kirkuk',
         'gov', 'Kirkuk',
         'price', 250000,
         'size', 80,
         'pp', 'rent',
         't', 'house',
         'ok', 1,
         'pd', 0,
         'pv', 1,
         'st', 'a',
         'photos', jsonb_build_array('https://example.invalid/load.jpg'),
         'ts', (extract(epoch from now()) * 1000)::bigint,
         'lt', 'load10k-codex-20270103'
       )
from generate_series(1, 1000) as gs(g)
on conflict (id) do nothing;

insert into public.ratings(id, data)
select 'load10k-codex-review-' || lpad(g::text, 6, '0'),
       jsonb_build_object('pid', 9900000000 + g, 'u', '07700000001', 's', 5, 't', 'Synthetic test review ' || g, 'lt', 'load10k-codex-20270103')
from generate_series(1, 1000) as gs(g)
on conflict (id) do nothing;

analyze public.props;
analyze public.ratings;
