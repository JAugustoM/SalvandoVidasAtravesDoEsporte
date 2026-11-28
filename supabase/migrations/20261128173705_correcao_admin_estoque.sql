-- Migration unit 1: schema_changes
-- Transaction mode: transactional
-- Boundary reason: default

SET check_function_bodies = false;

DROP FUNCTION public.admin_delete_user(id uuid);

DROP FUNCTION public.admin_update_user(p_id uuid, p_email text, p_senha text, p_nome text, p_telefone text, p_cpf text, p_funcao text, p_faixa public.faixa);

CREATE FUNCTION public.admin_delete_user (
  target_user_id uuid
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

    DELETE FROM auth.users WHERE id = target_user_id;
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
  p_faixa    public.faixa DEFAULT NULL::public.faixa,
  p_ativo    boolean      DEFAULT NULL::boolean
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

    IF NOT public.is_admin() AND auth.uid() <> p_id THEN
        RAISE EXCEPTION 'Acesso negado: Apenas administradores podem alterar outros usuários.';
    END IF;

    IF p_ativo IS NOT NULL AND NOT public.is_admin() THEN
        RAISE EXCEPTION 'Acesso negado: Apenas administradores podem alterar o status de ativação.';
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

    IF p_ativo IS NOT NULL THEN
        UPDATE public.users SET ativo = p_ativo WHERE id = p_id;
    END IF;
END;
$function$;

GRANT ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, text, text, text, public.faixa, boolean) TO anon;

GRANT ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, text, text, text, public.faixa, boolean) TO authenticated;

GRANT ALL ON FUNCTION public.admin_update_user(uuid, text, text, text, text, text, text, public.faixa, boolean) TO service_role;

CREATE OR REPLACE FUNCTION public.is_admin()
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
      WHERE id = auth.uid() AND role = 'admin' AND ativo = true
    );
$function$;

CREATE TRIGGER trigger_checar_estoque_emprestimo
  BEFORE INSERT ON public.emprestimos
  FOR EACH ROW
  EXECUTE FUNCTION public.checar_estoque_disponivel();

CREATE TRIGGER trigger_checar_estoque_perda
  BEFORE INSERT ON public.perdas
  FOR EACH ROW
  EXECUTE FUNCTION public.checar_estoque_disponivel();