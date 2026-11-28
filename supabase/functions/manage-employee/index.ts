import { createClient } from "@supabase/supabase-js";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};

type StaffRole = "officer" | "manager";
type EmployeeRequest = {
  action?: "create" | "update" | "delete";
  id?: string;
  fullName?: string;
  email?: string;
  password?: string;
  role?: StaffRole;
  isActive?: boolean;
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

const text = (value: unknown) => String(value ?? "").trim();
const validRole = (value: unknown): value is StaffRole =>
  value === "officer" || value === "manager";

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const publishableKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authorization = request.headers.get("Authorization") ?? "";
    if (!authorization.startsWith("Bearer ")) {
      return json({ error: "Authentication required" }, 401);
    }

    const userClient = createClient(supabaseUrl, publishableKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false },
    });
    const token = authorization.slice("Bearer ".length);
    const { data: userData, error: userError } = await userClient.auth.getUser(token);
    if (userError || !userData.user) return json({ error: "Invalid session" }, 401);

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: caller, error: callerError } = await admin
      .from("staff_profiles")
      .select("id, role, is_active")
      .eq("id", userData.user.id)
      .maybeSingle();
    if (callerError) throw callerError;
    if (!caller?.is_active || caller.role !== "manager") {
      return json({ error: "An active manager account is required" }, 403);
    }

    const body = (await request.json()) as EmployeeRequest;
    const action = body.action;
    if (!action) return json({ error: "Action is required" }, 400);

    if (action === "create") {
      const fullName = text(body.fullName);
      const email = text(body.email).toLowerCase();
      const password = String(body.password ?? "");
      if (fullName.length < 2 || !email.includes("@") || password.length < 8 || !validRole(body.role)) {
        return json({ error: "Valid name, email, role, and an 8-character password are required" }, 400);
      }

      const { data: created, error: createError } = await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
      });
      if (createError || !created.user) {
        return json({ error: createError?.message ?? "Could not create employee" }, 400);
      }

      const { error: profileError } = await admin.from("staff_profiles").insert({
        id: created.user.id,
        full_name: fullName,
        email,
        role: body.role,
        is_active: true,
      });
      if (profileError) {
        await admin.auth.admin.deleteUser(created.user.id);
        throw profileError;
      }
      await admin.from("staff_audit_events").insert({
        staff_id: caller.id,
        action: "create_employee",
        entity_type: "staff_profile",
        entity_id: created.user.id,
        details: { role: body.role, email },
      });
      return json({ employeeId: created.user.id });
    }

    const employeeId = text(body.id);
    if (!employeeId) return json({ error: "Employee id is required" }, 400);
    const { data: target, error: targetError } = await admin
      .from("staff_profiles")
      .select("id, email")
      .eq("id", employeeId)
      .maybeSingle();
    if (targetError) throw targetError;
    if (!target) return json({ error: "Employee was not found" }, 404);
    if (target.id === caller.id) {
      return json({ error: "Managers cannot modify or delete their own account" }, 400);
    }

    if (action === "update") {
      const fullName = text(body.fullName);
      const email = text(body.email).toLowerCase();
      const password = String(body.password ?? "");
      if (fullName.length < 2 || !email.includes("@") || !validRole(body.role) || typeof body.isActive !== "boolean") {
        return json({ error: "Valid employee details are required" }, 400);
      }
      if (password && password.length < 8) {
        return json({ error: "The new password must be at least 8 characters" }, 400);
      }
      if (email !== target.email || password) {
        const authChanges: { email?: string; password?: string } = {};
        if (email !== target.email) authChanges.email = email;
        if (password) authChanges.password = password;
        const { error } = await admin.auth.admin.updateUserById(employeeId, authChanges);
        if (error) return json({ error: error.message }, 400);
      }
      const { error: updateError } = await admin
        .from("staff_profiles")
        .update({ full_name: fullName, email, role: body.role, is_active: body.isActive })
        .eq("id", employeeId);
      if (updateError) throw updateError;
      await admin.from("staff_audit_events").insert({
        staff_id: caller.id,
        action: "update_employee",
        entity_type: "staff_profile",
        entity_id: employeeId,
        details: { role: body.role, email, is_active: body.isActive },
      });
      return json({ employeeId });
    }

    if (action === "delete") {
      const references = await Promise.all([
        admin.from("customers").select("id", { count: "exact", head: true }).eq("officer_id", employeeId),
        admin.from("loan_applications").select("id", { count: "exact", head: true }).or(`officer_id.eq.${employeeId},reviewed_by.eq.${employeeId}`),
        admin.from("loans").select("id", { count: "exact", head: true }).or(`officer_id.eq.${employeeId},disbursed_by.eq.${employeeId}`),
        admin.from("loan_payments").select("id", { count: "exact", head: true }).eq("recorded_by", employeeId),
        admin.from("staff_audit_events").select("id", { count: "exact", head: true }).eq("staff_id", employeeId),
      ]);
      const hasHistory = references.some((result) => result.error || (result.count ?? 0) > 0);
      if (hasHistory) {
        const { error } = await admin.from("staff_profiles").update({ is_active: false }).eq("id", employeeId);
        if (error) throw error;
        await admin.from("staff_audit_events").insert({
          staff_id: caller.id,
          action: "deactivate_employee",
          entity_type: "staff_profile",
          entity_id: employeeId,
          details: { reason: "Business history must be preserved" },
        });
        return json({ employeeId, deactivated: true });
      }

      await admin.from("staff_audit_events").insert({
        staff_id: caller.id,
        action: "delete_employee",
        entity_type: "staff_profile",
        entity_id: employeeId,
      });
      const { error: deleteError } = await admin.auth.admin.deleteUser(employeeId);
      if (deleteError) throw deleteError;
      return json({ employeeId, deleted: true });
    }

    return json({ error: "Unsupported action" }, 400);
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Unexpected error" }, 500);
  }
});
