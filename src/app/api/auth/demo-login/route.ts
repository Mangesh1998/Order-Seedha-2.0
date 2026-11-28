import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";

const DEMO_PERSONAS = {
  merchant: {
    email: "merchant.ramesh@orderseedha.local",
    name: "Ramesh Gupta (Merchant)",
    role: "merchant",
    redirectUrl: "/merchant/dashboard",
  },
  customer: {
    email: "customer.priya@orderseedha.local",
    name: "Priya Sharma (Customer)",
    role: "customer",
    redirectUrl: "/customer/dashboard",
  },
  admin: {
    email: "admin.lead@orderseedha.local",
    name: "Nagpur Pilot Lead (Admin)",
    role: "admin",
    redirectUrl: "/admin/dashboard",
  },
} as const;

const DEMO_PASSWORD = "SeedhaDemo2026!";

export async function POST(request: Request) {
  try {
    const body = await request.json();
    const personaKey = body.persona as keyof typeof DEMO_PERSONAS;

    if (!personaKey || !DEMO_PERSONAS[personaKey]) {
      return NextResponse.json({ error: "Invalid persona" }, { status: 400 });
    }

    const persona = DEMO_PERSONAS[personaKey];
    const admin = createAdminClient();

    // Check if user exists in auth.users
    const { data: listData, error: listError } = await admin.auth.admin.listUsers({
      page: 1,
      perPage: 50,
    });

    if (listError) {
      console.error("List users error:", listError);
      return NextResponse.json({ error: listError.message }, { status: 500 });
    }

    let existingUser = listData.users.find((u) => u.email === persona.email);

    if (!existingUser) {
      // Create user with confirmed email
      const { data: created, error: createError } = await admin.auth.admin.createUser({
        email: persona.email,
        password: DEMO_PASSWORD,
        email_confirm: true,
        user_metadata: {
          full_name: persona.name,
        },
      });

      if (createError) {
        console.error("Create demo user error:", createError);
        return NextResponse.json({ error: createError.message }, { status: 500 });
      }
      existingUser = created.user;
    } else {
      // Update password to ensure known credentials
      await admin.auth.admin.updateUserById(existingUser.id, {
        password: DEMO_PASSWORD,
      });
    }

    return NextResponse.json({
      success: true,
      email: persona.email,
      password: DEMO_PASSWORD,
      role: persona.role,
      redirectUrl: persona.redirectUrl,
    });
  } catch (err: any) {
    console.error("Demo login error:", err);
    return NextResponse.json({ error: err.message || "Internal server error" }, { status: 500 });
  }
}
