-- RUN ONLY in the isolated Supabase branch named load-test-10k.
delete from public.ratings where data->>'lt' = 'load10k-codex-20270103';
delete from public.props where data->>'lt' = 'load10k-codex-20270103';
