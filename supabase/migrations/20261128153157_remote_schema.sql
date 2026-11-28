-- Migration unit 1: schema_changes
-- Transaction mode: transactional
-- Boundary reason: default

SET check_function_bodies = false;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT DELETE, INSERT, SELECT, UPDATE ON TABLES TO anon;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT, USAGE ON SEQUENCES TO anon;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON ROUTINES TO anon;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT DELETE, INSERT, SELECT, UPDATE ON TABLES TO authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT, USAGE ON SEQUENCES TO authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON ROUTINES TO authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT DELETE, INSERT, SELECT, UPDATE ON TABLES TO service_role;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT, USAGE ON SEQUENCES TO service_role;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON ROUTINES TO service_role;

CREATE TYPE public.cor_kimono AS ENUM (
  'azul',
  'branco',
  'preto',
  'rosa'
);

CREATE TYPE public.faixa AS ENUM (
  'branca',
  'cinza',
  'amarela',
  'laranja',
  'verde',
  'azul',
  'roxa',
  'marrom',
  'preta'
);

CREATE TYPE public.faixa_etaria AS ENUM (
  'infantil',
  'adulto'
);

CREATE TYPE public.tamanho_kimono AS ENUM (
  'A0',
  'A1',
  'A2',
  'A3',
  'A4',
  'A5'
);

CREATE TYPE public.tipo_sanguineo AS ENUM (
  'a_positivo',
  'a_negativo',
  'b_positivo',
  'b_negativo',
  'ab_positivo',
  'ab_negativo',
  'o_positivo',
  'o_negativo'
);

CREATE FUNCTION public.admin_create_user (
  email    text,
  senha    text,
  role     text,
  nome     text,
  telefone text,
  cpf      text,
  funcao   text,
  faixa    public.faixa
)
  RETURNS uuid
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
DECLARE
    new_user_id uuid;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Unauthorized: Only admins can create users.';
    END IF;

    INSERT INTO auth.users (
        instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, 
        raw_app_meta_data, raw_user_meta_data, created_at, updated_at, 
        confirmation_token, recovery_token, email_change_token_new, email_change
    ) VALUES (
        '00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated', 
        email, extensions.crypt(senha, extensions.gen_salt('bf')), now(),
        '{"provider":"email","providers":["email"]}', '{}', now(), now(), 
        '', '', '', ''
    ) RETURNING id INTO new_user_id;

    INSERT INTO public.users (id, role, nome, telefone, cpf, email, funcao, faixa) 
    VALUES (new_user_id, role, nome, telefone, cpf, email, funcao, faixa)
    ON CONFLICT (id) DO UPDATE SET role = EXCLUDED.role;

    RETURN new_user_id;
END;
$function$;

GRANT ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, text, text, public.faixa) TO anon;

GRANT ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, text, text, public.faixa) TO authenticated;

GRANT ALL ON FUNCTION public.admin_create_user(text, text, text, text, text, text, text, public.faixa) TO service_role;

CREATE FUNCTION public.admin_delete_user (
  id uuid
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Apenas usuários admin podem deletar outros usuários.';
    END IF;
    
    DELETE FROM auth.users WHERE id = id;
END;
$function$;

GRANT ALL ON FUNCTION public.admin_delete_user(uuid) TO anon;

GRANT ALL ON FUNCTION public.admin_delete_user(uuid) TO authenticated;

GRANT ALL ON FUNCTION public.admin_delete_user(uuid) TO service_role;

CREATE FUNCTION public.admin_update_user (
  p_id       uuid,
  p_email    text         DEFAULT NULL::text,
  p_senha    text         DEFAULT NULL::text,
  p_nome     text         DEFAULT NULL::text,
  p_telefone text         DEFAULT NULL::text,
  p_cpf      text         DEFAULT NULL::text,
  p_funcao   text         DEFAULT NULL::text,
  p_faixa    public.faixa DEFAULT NULL::public.faixa
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Acesso negado: Usuário não autenticado.';
    END IF;

    IF p_email IS NOT NULL THEN
        UPDATE auth.users SET email = p_email WHERE id = p_id;
        UPDATE public.users SET email = p_email WHERE id = p_id;
    END IF;

    IF p_senha IS NOT NULL THEN
        UPDATE auth.users
        SET encrypted_password = extensions.crypt(p_senha, extensions.gen_salt('bf')),
            updated_at = now()
        WHERE id = p_id;
    END IF;

    IF p_nome IS NOT NULL THEN
        UPDATE public.users SET nome = p_nome WHERE id = p_id;
    END IF;

    IF p_telefone IS NOT NULL THEN
        UPDATE public.users SET telefone = p_telefone WHERE id = p_id;
    END IF;

    IF p_cpf IS NOT NULL THEN
        UPDATE public.users SET cpf = p_cpf WHERE id = p_id;
    END IF;

    IF p_funcao IS NOT NULL THEN
        UPDATE public.users SET funcao = p_funcao WHERE id = p_id;
    END IF;

    IF p_faixa IS NOT NULL THEN
        UPDATE public.users SET faixa = p_faixa WHERE id = p_id;
    END IF;
END;
$function$;

GRANT ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, text, text, text, public.faixa) TO anon;

GRANT ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, text, text, text, public.faixa) TO authenticated;

GRANT ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, text, text, text, public.faixa) TO service_role;

CREATE FUNCTION public.checar_estoque_disponivel()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  AS $function$
DECLARE
    v_estoque_atual INT;
    v_qtd_desejada INT;
BEGIN
    IF TG_TABLE_NAME = 'emprestimos' THEN
        v_qtd_desejada := 1; 
    ELSIF TG_TABLE_NAME = 'perdas' THEN
        v_qtd_desejada := NEW.quantidade;
    END IF;

    SELECT quantidade_disponivel INTO v_estoque_atual
    FROM public.estoque_kimonos
    WHERE cor = NEW.cor AND tamanho = NEW.tamanho;

    v_estoque_atual := COALESCE(v_estoque_atual, 0);

    IF v_estoque_atual < v_qtd_desejada THEN
        RAISE EXCEPTION 'Estoque insuficiente. Tentou retirar %, mas só há % kimono(s) % tamanho %.', 
            v_qtd_desejada, v_estoque_atual, NEW.cor, NEW.tamanho;
    END IF;

    RETURN NEW;
END;
$function$;

GRANT ALL ON FUNCTION public.checar_estoque_disponivel() TO anon;

GRANT ALL ON FUNCTION public.checar_estoque_disponivel() TO authenticated;

GRANT ALL ON FUNCTION public.checar_estoque_disponivel() TO service_role;

CREATE FUNCTION public.is_admin()
  RETURNS boolean
  LANGUAGE sql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  SELECT 
    current_user IN ('postgres', 'service_role') 
    OR 
    EXISTS (
      SELECT 1 FROM public.users
      WHERE id = auth.uid() AND role = 'admin'
    );
$function$;

GRANT ALL ON FUNCTION public.is_admin() TO anon;

GRANT ALL ON FUNCTION public.is_admin() TO authenticated;

GRANT ALL ON FUNCTION public.is_admin() TO service_role;

CREATE FUNCTION public.registrar_aula_completa (
  p_turma_id         integer,
  p_data             date,
  p_voluntario       uuid,
  p_observacao       text,
  p_alunos_presentes integer[]
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  AS $function$
DECLARE
    v_voluntario_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Acesso negado: Usuário não autenticado.';
    END IF;
    -- 1. Salva a observação da aula (Upsert: insere ou atualiza se já existir)
    INSERT INTO observacoes (voluntario, turma_id, data, observacao)
    VALUES (p_voluntario, p_turma_id, p_data, p_observacao)
    ON CONFLICT ON CONSTRAINT observacoes_turma_data_key
    DO UPDATE SET
        observacao = EXCLUDED.observacao,
        voluntario = EXCLUDED.voluntario; -- Opcional: atualiza qual voluntário editou por último

    -- 2. Remove as presenças antigas de quem NÃO está na lista de presentes de hoje
    DELETE FROM presencas
    WHERE turma_id = p_turma_id
      AND data = p_data
      AND NOT (aluno_id = ANY(p_alunos_presentes));

    -- 3. Insere as novas presenças, ignorando as que já existem
    INSERT INTO presencas (aluno_id, turma_id, data)
    SELECT unnest(p_alunos_presentes), p_turma_id, p_data
    ON CONFLICT ON CONSTRAINT presencas_aluno_turma_data_key DO NOTHING;
END;
$function$;

GRANT ALL ON FUNCTION public.registrar_aula_completa(integer, date, uuid, text, integer[]) TO anon;

GRANT ALL ON FUNCTION public.registrar_aula_completa(integer, date, uuid, text, integer[]) TO authenticated;

GRANT ALL ON FUNCTION public.registrar_aula_completa(integer, date, uuid, text, integer[]) TO service_role;

CREATE FUNCTION public.registrar_devolucao (
  p_emprestimo_id uuid,
  p_com_dano      boolean,
  p_motivo_dano   text    DEFAULT 'Devolvido com dano'::text
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  AS $function$
DECLARE
    v_cor text;
    v_tamanho text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Acesso negado: Usuário não autenticado.';
    END IF;

    UPDATE public.emprestimos
    SET data_devolucao = CURRENT_DATE
    WHERE id = p_emprestimo_id AND data_devolucao IS NULL
    RETURNING cor, tamanho INTO v_cor, v_tamanho;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Não é possível registrar devolução de kimono que não esteja emprestado.';
    END IF;

    IF p_com_dano THEN
        INSERT INTO public.perdas (cor, tamanho, quantidade, motivo)
        VALUES (v_cor, v_tamanho, 1, p_motivo_dano); 
    END IF;
END;
$function$;

GRANT ALL ON FUNCTION public.registrar_devolucao(uuid, boolean, text) TO anon;

GRANT ALL ON FUNCTION public.registrar_devolucao(uuid, boolean, text) TO authenticated;

GRANT ALL ON FUNCTION public.registrar_devolucao(uuid, boolean, text) TO service_role;

CREATE OR REPLACE FUNCTION public.rls_auto_enable()
  RETURNS event_trigger
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'pg_catalog'
  AS $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$;

GRANT ALL ON FUNCTION public.rls_auto_enable() TO anon;

GRANT ALL ON FUNCTION public.rls_auto_enable() TO authenticated;

GRANT ALL ON FUNCTION public.rls_auto_enable() TO service_role;

CREATE TABLE public.alunos (
  id                 integer               GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  nome               text                  NOT NULL,
  cpf                text                  NOT NULL,
  nascimento         date                  NOT NULL,
  contato            text,
  contato_emergencia text,
  email              text                  NOT NULL,
  faixa              public.faixa          NOT NULL,
  grau               smallint              NOT NULL,
  tipo_sanguineo     public.tipo_sanguineo NOT NULL,
  data_entrada       date                  DEFAULT CURRENT_DATE NOT NULL,
  link_foto          text,
  id_responsavel     integer,
  id_turma           integer,
  ativo              boolean               DEFAULT true NOT NULL,
  federado           boolean               DEFAULT true NOT NULL,
  id_ficha           integer,
  apelido            text,
  usar_apelido       boolean               DEFAULT false NOT NULL,
  p_medica1          boolean               DEFAULT false NOT NULL,
  p_medica2          boolean               DEFAULT false NOT NULL,
  p_medica3          boolean               DEFAULT false NOT NULL,
  p_medica4          boolean               DEFAULT false NOT NULL,
  p_medica5          boolean               DEFAULT false NOT NULL,
  observacao_medica  text
);

ALTER TABLE public.alunos
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.alunos
  ADD CONSTRAINT alunos_cpf_key UNIQUE (cpf);

ALTER TABLE public.alunos
  ADD CONSTRAINT alunos_id_ficha_key UNIQUE (id_ficha);

ALTER TABLE public.alunos
  ADD CONSTRAINT alunos_pkey PRIMARY KEY (id);

ALTER TABLE public.alunos
  ADD CONSTRAINT contato_emergencia_valido CHECK (contato_emergencia ~ '^[0-9]{10,11}$'::text);

ALTER TABLE public.alunos
  ADD CONSTRAINT contato_valido CHECK (contato ~ '^[0-9]{10,11}$'::text);

ALTER TABLE public.alunos
  ADD CONSTRAINT cpf_valido CHECK (cpf ~ '^[0-9]{11}$'::text);

ALTER TABLE public.alunos
  ADD CONSTRAINT email_valido CHECK (email ~ '^[\w\-\.]+@([\w-]+\.)+[\w-]{2,}$'::text);

ALTER TABLE public.alunos
  ADD CONSTRAINT grau_valido CHECK (grau >= 0 AND grau < 5);

GRANT ALL ON public.alunos TO anon;

GRANT ALL ON public.alunos TO authenticated;

GRANT ALL ON public.alunos TO service_role;

CREATE POLICY "Give full access to all authenticated users" ON public.alunos
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.doacoes (
  id         integer               GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  doador     text                  NOT NULL,
  cor        public.cor_kimono     NOT NULL,
  tamanho    public.tamanho_kimono NOT NULL,
  quantidade integer               NOT NULL,
  data       date                  DEFAULT CURRENT_DATE NOT NULL
);

ALTER TABLE public.doacoes
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.doacoes
  ADD CONSTRAINT doacoes_pkey PRIMARY KEY (id);

ALTER TABLE public.doacoes
  ADD CONSTRAINT doacoes_quantidade_check CHECK (quantidade > 0);

GRANT ALL ON public.doacoes TO anon;

GRANT ALL ON public.doacoes TO authenticated;

GRANT ALL ON public.doacoes TO service_role;

CREATE POLICY "Give full access to all authenticated users" ON public.doacoes
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.emprestimos (
  id             integer               GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  aluno_id       integer               NOT NULL,
  cor            public.cor_kimono     NOT NULL,
  tamanho        public.tamanho_kimono NOT NULL,
  data           date                  DEFAULT CURRENT_DATE NOT NULL,
  data_devolucao date
);

ALTER TABLE public.emprestimos
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.emprestimos
  ADD CONSTRAINT emprestimos_aluno_id_fkey FOREIGN KEY (aluno_id) REFERENCES public.alunos(id);

ALTER TABLE public.emprestimos
  ADD CONSTRAINT emprestimos_pkey PRIMARY KEY (id);

GRANT ALL ON public.emprestimos TO anon;

GRANT ALL ON public.emprestimos TO authenticated;

GRANT ALL ON public.emprestimos TO service_role;

CREATE UNIQUE INDEX uk_apenas_um_emprestimo_ativo ON public.emprestimos (aluno_id)
  WHERE data_devolucao IS NULL;

CREATE POLICY "Give full access to all authenticated users" ON public.emprestimos
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.observacoes (
  id         integer GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  voluntario uuid    NOT NULL,
  observacao text    NOT NULL,
  data       date    DEFAULT CURRENT_DATE NOT NULL,
  turma_id   integer NOT NULL
);

ALTER TABLE public.observacoes
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.observacoes
  ADD CONSTRAINT observacoes_pkey PRIMARY KEY (id);

ALTER TABLE public.observacoes
  ADD CONSTRAINT observacoes_turma_data_key UNIQUE (turma_id, DATA);

GRANT ALL ON public.observacoes TO anon;

GRANT ALL ON public.observacoes TO authenticated;

GRANT ALL ON public.observacoes TO service_role;

CREATE POLICY "Give full access to all authenticated users" ON public.observacoes
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.perdas (
  id         integer               GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  cor        public.cor_kimono     NOT NULL,
  tamanho    public.tamanho_kimono NOT NULL,
  quantidade integer               NOT NULL,
  motivo     text                  NOT NULL,
  data       date                  DEFAULT CURRENT_DATE NOT NULL
);

ALTER TABLE public.perdas
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.perdas
  ADD CONSTRAINT perdas_pkey PRIMARY KEY (id);

ALTER TABLE public.perdas
  ADD CONSTRAINT perdas_quantidade_check CHECK (quantidade > 0);

GRANT ALL ON public.perdas TO anon;

GRANT ALL ON public.perdas TO authenticated;

GRANT ALL ON public.perdas TO service_role;

CREATE POLICY "Give full access to all authenticated users" ON public.perdas
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.presencas (
  id       integer GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  aluno_id integer NOT NULL,
  turma_id integer NOT NULL,
  data     date    DEFAULT CURRENT_DATE NOT NULL
);

ALTER TABLE public.presencas
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.presencas
  ADD CONSTRAINT presencas_aluno_id_fkey FOREIGN KEY (aluno_id) REFERENCES public.alunos(id) ON UPDATE CASCADE ON DELETE CASCADE;

ALTER TABLE public.presencas
  ADD CONSTRAINT presencas_aluno_turma_data_key UNIQUE (aluno_id, turma_id, DATA);

ALTER TABLE public.presencas
  ADD CONSTRAINT presencas_pkey PRIMARY KEY (id);

GRANT ALL ON public.presencas TO anon;

GRANT ALL ON public.presencas TO authenticated;

GRANT ALL ON public.presencas TO service_role;

CREATE POLICY "Give full access to all authenticated users" ON public.presencas
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.responsaveis (
  id      integer GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  nome    text    NOT NULL,
  cpf     text    NOT NULL,
  contato text    NOT NULL,
  email   text    NOT NULL,
  ativo   boolean DEFAULT true NOT NULL
);

ALTER TABLE public.responsaveis
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.responsaveis
  ADD CONSTRAINT contato_valido CHECK (contato ~ '^[0-9]{10,11}$'::text);

ALTER TABLE public.responsaveis
  ADD CONSTRAINT cpf_valido CHECK (cpf ~ '^[0-9]{11}$'::text);

ALTER TABLE public.responsaveis
  ADD CONSTRAINT email_valido CHECK (email ~ '^[\w\-\.]+@([\w-]+\.)+[\w-]{2,}$'::text);

ALTER TABLE public.responsaveis
  ADD CONSTRAINT responsaveis_cpf_key UNIQUE (cpf);

ALTER TABLE public.responsaveis
  ADD CONSTRAINT responsaveis_pkey PRIMARY KEY (id);

ALTER TABLE public.alunos
  ADD CONSTRAINT alunos_id_responsavel_fkey FOREIGN KEY (id_responsavel) REFERENCES public.responsaveis(id) ON UPDATE CASCADE ON DELETE SET NULL;

GRANT ALL ON public.responsaveis TO anon;

GRANT ALL ON public.responsaveis TO authenticated;

GRANT ALL ON public.responsaveis TO service_role;

CREATE POLICY "Give full access to all authenticated users" ON public.responsaveis
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.turmas (
  id             integer                GENERATED BY DEFAULT AS IDENTITY NOT NULL,
  nome           text                   NOT NULL,
  faixa_etaria   public.faixa_etaria    NOT NULL,
  horario_inicio time without time zone NOT NULL,
  horario_fim    time without time zone NOT NULL,
  ativo          boolean                DEFAULT false NOT NULL,
  e_segunda      boolean                DEFAULT false NOT NULL,
  e_terca        boolean                DEFAULT false NOT NULL,
  e_quarta       boolean                DEFAULT false NOT NULL,
  e_quinta       boolean                DEFAULT false NOT NULL,
  e_sexta        boolean                DEFAULT false NOT NULL,
  e_sabado       boolean                DEFAULT false NOT NULL,
  e_domingo      boolean                DEFAULT false NOT NULL,
  descricao      text                   NOT NULL
);

ALTER TABLE public.turmas
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.turmas
  ADD CONSTRAINT turmas_pkey PRIMARY KEY (id);

ALTER TABLE public.alunos
  ADD CONSTRAINT alunos_id_turma_fkey FOREIGN KEY (id_turma) REFERENCES public.turmas(id) ON UPDATE CASCADE ON DELETE SET NULL;

ALTER TABLE public.observacoes
  ADD CONSTRAINT observacoes_turma_id_fkey FOREIGN KEY (turma_id) REFERENCES public.turmas(id) ON UPDATE CASCADE ON DELETE CASCADE;

ALTER TABLE public.presencas
  ADD CONSTRAINT presencas_turma_id_fkey FOREIGN KEY (turma_id) REFERENCES public.turmas(id) ON UPDATE CASCADE ON DELETE RESTRICT;

GRANT ALL ON public.turmas TO anon;

GRANT ALL ON public.turmas TO authenticated;

GRANT ALL ON public.turmas TO service_role;

CREATE POLICY "Give full access to all authenticated users" ON public.turmas
  TO authenticated
  USING (true)
  WITH CHECK (true);

CREATE TABLE public.users (
  id       uuid         NOT NULL,
  role     text         DEFAULT 'user'::text NOT NULL,
  nome     text         NOT NULL,
  telefone text         NOT NULL,
  cpf      text         NOT NULL,
  email    text         NOT NULL,
  ativo    boolean      DEFAULT true NOT NULL,
  funcao   text         DEFAULT ''::text NOT NULL,
  faixa    public.faixa NOT NULL
);

ALTER PUBLICATION supabase_realtime ADD TABLE public.users;

COMMENT ON TABLE public.users IS 'Tabela de usuarios contendo permissões de acesso';

ALTER TABLE public.users
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.users
  ADD CONSTRAINT cpf_valido CHECK (cpf ~ '^[0-9]{11}$'::text);

ALTER TABLE public.users
  ADD CONSTRAINT telefone_valido CHECK (telefone ~ '^[0-9]{10,11}$'::text);

ALTER TABLE public.users
  ADD CONSTRAINT users_cpf_key UNIQUE (cpf);

ALTER TABLE public.users
  ADD CONSTRAINT users_email_key UNIQUE (email);

ALTER TABLE public.users
  ADD CONSTRAINT users_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON UPDATE CASCADE ON DELETE CASCADE;

ALTER TABLE public.users
  ADD CONSTRAINT users_pkey PRIMARY KEY (id);

ALTER TABLE public.observacoes
  ADD CONSTRAINT observacoes_voluntario_fkey FOREIGN KEY (voluntario) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;

GRANT ALL ON public.users TO anon;

GRANT ALL ON public.users TO authenticated;

GRANT ALL ON public.users TO service_role;

CREATE POLICY "Admins can delete users" ON public.users
  FOR DELETE
  USING (public.is_admin());

CREATE POLICY "Admins can insert users" ON public.users
  FOR INSERT
  WITH CHECK (public.is_admin());

CREATE POLICY "Admins can update users" ON public.users
  FOR UPDATE
  USING (public.is_admin());

CREATE POLICY "Users can view all users" ON public.users
  FOR SELECT
  TO authenticated
  USING (true);

CREATE VIEW public.dashboard_ultimas_presencas WITH (security_invoker=true) AS SELECT a.id AS aluno_id,
    a.nome AS aluno_nome,
    max(p.data) AS data_ultima_presenca,
        CASE
            WHEN (max(p.data) IS NOT NULL) THEN (CURRENT_DATE - max(p.data))
            ELSE NULL::integer
        END AS dias_desde_ultima_presenca
   FROM (public.alunos a
     LEFT JOIN public.presencas p ON ((a.id = p.aluno_id)))
  GROUP BY a.id, a.nome;

GRANT ALL ON public.dashboard_ultimas_presencas TO anon;

GRANT ALL ON public.dashboard_ultimas_presencas TO authenticated;

GRANT ALL ON public.dashboard_ultimas_presencas TO service_role;

CREATE VIEW public.estoque_kimonos WITH (security_invoker=true) AS SELECT cor,
    tamanho,
    sum(alteracao) AS quantidade_disponivel
   FROM ( SELECT doacoes.cor,
            doacoes.tamanho,
            doacoes.quantidade AS alteracao
           FROM public.doacoes
        UNION ALL
         SELECT emprestimos.cor,
            emprestimos.tamanho,
            '-1'::integer AS alteracao
           FROM public.emprestimos
          WHERE (emprestimos.data_devolucao IS NULL)
        UNION ALL
         SELECT perdas.cor,
            perdas.tamanho,
            (- perdas.quantidade) AS alteracao
           FROM public.perdas) movimentacoes
  GROUP BY cor, tamanho
 HAVING (sum(alteracao) > 0);

GRANT ALL ON public.estoque_kimonos TO anon;

GRANT ALL ON public.estoque_kimonos TO authenticated;

GRANT ALL ON public.estoque_kimonos TO service_role;

CREATE EVENT TRIGGER ensure_rls
  ON ddl_command_end
  WHEN TAG IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
  EXECUTE FUNCTION public.rls_auto_enable();
