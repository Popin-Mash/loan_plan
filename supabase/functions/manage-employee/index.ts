import { createClient } from "@supabase/supabase-js";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info",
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
  phone?: string;
  gender?: "female" | "male" | "other";
  dateOfBirth?: string;
  nationalId?: string;
  address?: string;
  jobTitle?: string;
  startDate?: string;
  notes?: string;
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

const text = (value: unknown) => String(value ?? "").trim();
const validRole = (value: unknown): value is StaffRole =>
  value === "officer" || value === "manager";
const validGender = (value: unknown) =>
  value === "female" || value === "male" || value === "other";
const validDate = (value: unknown) => {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }
  const [year, month, day] = value.split("-").map(Number);
  const parsed = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(parsed.getTime()) &&
    parsed.getUTCFullYear() === year &&
    parsed.getUTCMonth() + 1 === month &&
    parsed.getUTCDate() === day;
};
const dateAtMost = (value: unknown, latest: Date) =>
  validDate(value) && new Date(`${value}T00:00:00Z`) <= latest;
const addUtcYearsClamped = (base: Date, years: number) => {
  const year = base.getUTCFullYear() + years;
  const month = base.getUTCMonth();
  const maxDay = new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
  const day = Math.min(base.getUTCDate(), maxDay);
  return new Date(Date.UTC(year, month, day));
};
const errorMessage = (error: unknown) => {
  if (error instanceof Error) return error.message;
  if (
    typeof error === "object" && error !== null && "message" in error &&
    typeof (error as { message: unknown }).message === "string"
  ) {
    return (error as { message: string }).message;
  }
  return "Unexpected error";
};
const profileDetails = (body: EmployeeRequest) => ({
  phone: text(body.phone),
  gender: body.gender,
  date_of_birth: body.dateOfBirth,
  national_id: text(body.nationalId) || null,
  current_address: text(body.address),
  job_title: text(body.jobTitle),
  start_date: body.startDate,
  notes: text(body.notes),
});
const validProfileDetails = (body: EmployeeRequest) => {
  const now = new Date();
  return text(body.phone).length <= 32 &&
    text(body.phone).replace(/\D/g, "").length >= 8 &&
    validGender(body.gender) &&
    dateAtMost(body.dateOfBirth, addUtcYearsClamped(now, -16)) &&
    text(body.nationalId).length <= 50 &&
    text(body.address).length >= 4 && text(body.address).length <= 300 &&
    text(body.jobTitle).length >= 2 && text(body.jobTitle).length <= 100 &&
    dateAtMost(body.startDate, addUtcYearsClamped(now, 1)) &&
    text(body.notes).length <= 500;
};

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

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
    const { data: userData, error: userError } = await userClient.auth.getUser(
      token,
    );
    if (userError || !userData.user) {
      return json({ error: "Invalid session" }, 401);
    }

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
      if (
        fullName.length < 2 || !email.includes("@") || password.length < 8 ||
        !validRole(body.role) ||
        (body.isActive !== undefined && typeof body.isActive !== "boolean") ||
        !validProfileDetails(body)
      ) {
        return json({
          error:
            "Complete, valid employee details and an 8-character password are required",
        }, 400);
      }

      const { data: created, error: createError } = await admin.auth.admin
        .createUser({
          email,
          password,
          email_confirm: true,
          user_metadata: {
            full_name: fullName,
          },
        });
      if (createError || !created.user) {
        return json({
          error: createError?.message ?? "Could not create employee",
        }, 400);
      }

      const { error: profileError } = await admin.from("staff_profiles").insert(
        {
          id: created.user.id,
          full_name: fullName,
          email,
          role: body.role,
          is_active: body.isActive ?? true,
          ...profileDetails(body),
        },
      );
      if (profileError) {
        await admin.auth.admin.deleteUser(created.user.id);
        if (profileError.code === "23505") {
          return json(
            { error: "Employee ID or national ID already exists" },
            409,
          );
        }
        throw profileError;
      }
      await admin.from("staff_audit_events").insert({
        staff_id: caller.id,
        action: "create_employee",
        entity_type: "staff_profile",
        entity_id: created.user.id,
        details: { role: body.role, email, is_active: body.isActive ?? true },
      });
      return json({ employeeId: created.user.id });
    }

    const employeeId = text(body.id);
    if (!employeeId) return json({ error: "Employee id is required" }, 400);
    const { data: target, error: targetError } = await admin
      .from("staff_profiles")
      .select(
        "id, full_name, email, role, is_active, phone, gender, date_of_birth, national_id, current_address, job_title, start_date, notes, avatar_path",
      )
      .eq("id", employeeId)
      .maybeSingle();
    if (targetError) throw targetError;
    if (!target) return json({ error: "Employee was not found" }, 404);
    if (target.id === caller.id) {
      return json({
        error: "Managers cannot modify or delete their own account",
      }, 400);
    }

    if (action === "update") {
      const fullName = text(body.fullName);
      const email = text(body.email).toLowerCase();
      const password = String(body.password ?? "");
      if (
        fullName.length < 2 || !email.includes("@") || !validRole(body.role) ||
        typeof body.isActive !== "boolean" || !validProfileDetails(body)
      ) {
        return json({ error: "Valid employee details are required" }, 400);
      }
      if (password && password.length < 8) {
        return json(
          { error: "The new password must be at least 8 characters" },
          400,
        );
      }
      // Update staff_profiles first so DB constraints (e.g. duplicate national
      // ID or email) reject before Auth credentials are mutated, and a failed
      // Auth update can cleanly restore the exact previous profile snapshot.
      const { error: updateError } = await admin
        .from("staff_profiles")
        .update({
          full_name: fullName,
          email,
          role: body.role,
          is_active: body.isActive,
          ...profileDetails(body),
        })
        .eq("id", employeeId);
      if (updateError) {
        if (updateError.code === "23505") {
          return json(
            { error: "Employee email, ID, or national ID already exists" },
            409,
          );
        }
        throw updateError;
      }
      const authChanges: {
        email?: string;
        email_confirm?: boolean;
        password?: string;
        user_metadata: Record<string, string>;
      } = {
        user_metadata: {
          full_name: fullName,
        },
      };
      if (email !== target.email) {
        authChanges.email = email;
        authChanges.email_confirm = true;
      }
      if (password) authChanges.password = password;
      const { error: authUpdateError } = await admin.auth.admin.updateUserById(
        employeeId,
        authChanges,
      );
      if (authUpdateError) {
        await admin
          .from("staff_profiles")
          .update({
            full_name: target.full_name,
            email: target.email,
            role: target.role,
            is_active: target.is_active,
            phone: target.phone,
            gender: target.gender,
            date_of_birth: target.date_of_birth,
            national_id: target.national_id,
            current_address: target.current_address,
            job_title: target.job_title,
            start_date: target.start_date,
            notes: target.notes,
          })
          .eq("id", employeeId);
        return json({ error: authUpdateError.message }, 400);
      }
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
        admin.from("customers").select("id", { count: "exact", head: true }).eq(
          "officer_id",
          employeeId,
        ),
        admin.from("loan_applications").select("id", {
          count: "exact",
          head: true,
        }).or(`officer_id.eq.${employeeId},reviewed_by.eq.${employeeId}`),
        admin.from("loans").select("id", { count: "exact", head: true }).or(
          `officer_id.eq.${employeeId},disbursed_by.eq.${employeeId}`,
        ),
        admin.from("loan_payments").select("id", { count: "exact", head: true })
          .eq("recorded_by", employeeId),
        admin.from("staff_audit_events").select("id", {
          count: "exact",
          head: true,
        }).eq("staff_id", employeeId),
      ]);
      const referenceError = references.find((result) => result.error)?.error;
      if (referenceError) throw referenceError;
      const hasHistory = references.some((result) => (result.count ?? 0) > 0);
      const deactivateForHistory = async () => {
        const { error } = await admin.from("staff_profiles").update({
          is_active: false,
        }).eq("id", employeeId);
        if (error) throw error;
        await admin.from("staff_audit_events").insert({
          staff_id: caller.id,
          action: "deactivate_employee",
          entity_type: "staff_profile",
          entity_id: employeeId,
          details: { reason: "Business history must be preserved" },
        });
        return json({ employeeId, deactivated: true });
      };
      if (hasHistory) {
        return await deactivateForHistory();
      }

      const { error: deleteError } = await admin.auth.admin.deleteUser(
        employeeId,
      );
      if (deleteError) {
        const message = deleteError.message.toLowerCase();
        if (
          message.includes("foreign key") ||
          message.includes("violates") ||
          message.includes("database error deleting user")
        ) {
          return await deactivateForHistory();
        }
        throw deleteError;
      }
      await admin.from("staff_audit_events").insert({
        staff_id: caller.id,
        action: "delete_employee",
        entity_type: "staff_profile",
        entity_id: employeeId,
      });
      if (target.avatar_path) {
        await admin.storage.from("staff-avatars").remove([
          target.avatar_path,
        ]).catch(() => {});
      }
      return json({ employeeId, deleted: true });
    }

    return json({ error: "Unsupported action" }, 400);
  } catch (error) {
    return json({
      error: errorMessage(error),
    }, 500);
  }
});
