-- Migration unit 1: schema_changes
-- Transaction mode: transactional
-- Boundary reason: default

ALTER TABLE public.alunos
  DROP CONSTRAINT email_valido;

ALTER TABLE public.alunos
  ALTER COLUMN email DROP NOT NULL;

ALTER TABLE public.alunos
  ADD CONSTRAINT email_valido CHECK (email IS NULL OR email ~ '^[\w\-\.]+@([\w-]+\.)+[\w-]{2,}$'::text);