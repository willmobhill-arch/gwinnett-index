-- spatial_ref_sys: public read, no public write.
--
-- NOT A MIGRATION YET. This must run as `supabase_admin` (the table's owner), which
-- the project's `postgres` role cannot become. Measured on 2026-12-02 against
-- losmnziukaqptxhqnhjh:
--
--   ALTER TABLE ... ENABLE ROW LEVEL SECURITY  -> ERROR 42501 must be owner
--   REVOKE ... FROM anon, authenticated         -> succeeds and changes nothing:
--       the grants were made by supabase_admin, so relacl is unchanged
--       (the "check the ACL, not the exit code" trap in CLAUDE.md).
--
-- The exposure is real, not theoretical: as `anon`, inside a transaction that was
-- rolled back, an INSERT of srid 990001 and an UPDATE of srid 4326 both succeeded.
-- Anyone with the published anon key could do the same over
-- /rest/v1/spatial_ref_sys. The earlier migrations (20260812173957, 20260812174553)
-- called this table harmless reference data. It is not: the resolver and every
-- ST_Transform read these rows, so rewriting the 4326/4269 definitions would move
-- points and make the resolver return the wrong jurisdiction, confidently.
--
-- Handing this off: open a Supabase support ticket asking them to run this file as
-- supabase_admin. Once it has been applied, copy it into db/migrations/ under the
-- name and timestamp the ledger records, so db/verify_migrations.py stays clean.
-- Until then it lives here, because a file in db/migrations/ with no ledger entry
-- fails that check.

ALTER TABLE public.spatial_ref_sys ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS public_read ON public.spatial_ref_sys;
CREATE POLICY public_read ON public.spatial_ref_sys
  FOR SELECT TO anon, authenticated USING (true);

-- Belt and braces: with RLS on and no write policy, writes are already denied.
-- Revoke at the grant level too, the same as the other 14 tables.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
  ON public.spatial_ref_sys FROM anon, authenticated;

-- Verify as anon, not as the owner. Expected: count = 8500, then 42501 on the insert.
--   BEGIN; SET LOCAL ROLE anon;
--   SELECT count(*) FROM public.spatial_ref_sys;
--   INSERT INTO public.spatial_ref_sys(srid,auth_name,auth_srid,srtext,proj4text)
--     VALUES (990001,'TEST',1,'x','x');
--   ROLLBACK;
-- And: SELECT relacl FROM pg_class WHERE oid = 'public.spatial_ref_sys'::regclass;
--   anon and authenticated should show `r` only.
