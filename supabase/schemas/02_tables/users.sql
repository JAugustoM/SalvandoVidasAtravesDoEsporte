CREATE TABLE IF NOT EXISTS public.users (
  id UUID NOT NULL PRIMARY KEY REFERENCES auth.users(id)
    ON UPDATE CASCADE
    ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'user'::TEXT,
  nome TEXT NOT NULL,
  telefone TEXT NOT NULL
    CONSTRAINT telefone_valido
    CHECK (telefone ~ '^[0-9]{10,11}$'),
  cpf TEXT NOT NULL UNIQUE
    CONSTRAINT cpf_valido
    CHECK (cpf ~ '^[0-9]{11}$'),
  email TEXT NOT NULL UNIQUE,
  ativo BOOLEAN NOT NULL DEFAULT TRUE,
  funcao TEXT NOT NULL DEFAULT ''::TEXT,
  faixa public.faixa NOT NULL
);

COMMENT ON TABLE public.users IS 'Tabela de usuarios contendo permissões de acesso';

ALTER PUBLICATION supabase_realtime ADD TABLE public.users;

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

-- As policies de public.users ficam em 04_functions/is_admin.sql,
-- pois dependem da função public.is_admin().
