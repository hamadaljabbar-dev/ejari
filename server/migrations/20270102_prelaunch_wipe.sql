-- Pre-launch wipe of test data (approved). Keeps: profiles of admin / cs (suroo) / Google Play review account,
-- settings, secret, push_kv (VAPID + hooks). Removes the test account 07723419060 and all user content.
begin;
delete from public.notifs; delete from public.logs; delete from public.dms; delete from public.activity;
delete from public.pays; delete from public.track_seen; delete from public.reads; delete from public.sv_offers;
delete from public.msgs; delete from public.pstats; delete from public.sv_msgs; delete from public.wallet_tx;
delete from public.push_subs; delete from public.svc; delete from public.otp_log; delete from public.wr_sent;
delete from public.props; delete from public.seen; delete from public.cars; delete from public.login_fail;
delete from public.searches; delete from public.ss_sent; delete from public.wants; delete from public.ai_usage;
delete from public.market; delete from public.ratings; delete from public.techs; delete from public.vid_state;
delete from public.anns; delete from public.apps; delete from public.car_alerts; delete from public.car_dealers;
delete from public.cars_rp; delete from public.contract_purge; delete from public.errlog; delete from public.fb;
delete from public.job_apps; delete from public.jobs; delete from public.market_rp; delete from public.otp;
delete from public.otp_test; delete from public.promo_try; delete from public.reports; delete from public.stories;
delete from public.story_rp; delete from public.story_seen; delete from public.story_trash; delete from public.sv_loc;
delete from public.teaser_cards; delete from public.teaser_guesses; delete from public.vid_codes; delete from public.vip_ads;
delete from public.wallet_codes; delete from public.wallet_redeem_fail; delete from public.wm_sent;
delete from public.wallets where phone <> '07705020400';
update public.wallets set bal = 0, tin = 0, tout = 0, ts = (extract(epoch from now())*1000)::bigint where phone = '07705020400';
delete from auth.users where id = (select id from public.profiles where phone = '07723419060');
delete from public.profiles where phone = '07723419060';
commit;
