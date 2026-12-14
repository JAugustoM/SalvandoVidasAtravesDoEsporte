-- Migration unit 1: schema_changes
-- Transaction mode: transactional
-- Boundary reason: default

ALTER TABLE public.alunos
  DROP CONSTRAINT cpf_valido;

ALTER TABLE public.alunos
  ALTER COLUMN cpf DROP NOT NULL;

ALTER TABLE public.alunos
  ADD CONSTRAINT cpf_valido CHECK (cpf IS NULL OR cpf ~ '^[0-9]{11}$'::text);