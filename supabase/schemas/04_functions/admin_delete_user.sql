CREATE OR REPLACE FUNCTION public.admin_delete_user(target_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Apenas usuários admin podem deletar outros usuários.';
    END IF;

    DELETE FROM auth.users WHERE id = target_user_id;
END;
$function$;
