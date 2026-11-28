"use client";

import { useState, Suspense } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { Store, ShoppingBag, ShieldCheck, ArrowRight, Loader2, KeyRound, AlertCircle } from "lucide-react";

function LoginForm() {
  const router = useRouter();
  const searchParams = useSearchParams();
  const redirectTarget = searchParams.get("redirect");

  const [loadingPersona, setLoadingPersona] = useState<string | null>(null);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [fullName, setFullName] = useState("");
  const [isSignUp, setIsSignUp] = useState(false);
  const [formLoading, setFormLoading] = useState(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  const supabase = createClient();

  const handleDemoLogin = async (persona: "merchant" | "customer" | "admin") => {
    setLoadingPersona(persona);
    setErrorMsg(null);
    try {
      const res = await fetch("/api/auth/demo-login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ persona }),
      });

      const data = await res.json();
      if (!res.ok) {
        throw new Error(data.error || "Failed to initialize demo account");
      }

      // Client sign-in with known demo credentials
      const { error: signInError } = await supabase.auth.signInWithPassword({
        email: data.email,
        password: data.password,
      });

      if (signInError) {
        throw new Error(signInError.message);
      }

      router.push(redirectTarget || data.redirectUrl);
      router.refresh();
    } catch (err: any) {
      setErrorMsg(err.message || "Failed to authenticate demo user");
      setLoadingPersona(null);
    }
  };

  const handleEmailAuth = async (e: React.FormEvent) => {
    e.preventDefault();
    setFormLoading(true);
    setErrorMsg(null);
    setSuccessMsg(null);

    try {
      if (isSignUp) {
        const { data, error } = await supabase.auth.signUp({
          email,
          password,
          options: {
            data: {
              full_name: fullName,
            },
          },
        });
        if (error) throw error;
        if (data.session) {
          router.push(redirectTarget || "/customer/dashboard");
          router.refresh();
        } else {
          setSuccessMsg("Account created! Please check your email or proceed with login.");
        }
      } else {
        const { error } = await supabase.auth.signInWithPassword({
          email,
          password,
        });
        if (error) throw error;

        // Fetch user profile to determine role
        const { data: profile } = await supabase
          .from("profiles")
          .select("role")
          .single();

        const role = (profile as any)?.role || "customer";
        const destination =
          role === "merchant"
            ? "/merchant/dashboard"
            : role === "admin"
            ? "/admin/dashboard"
            : "/customer/dashboard";

        router.push(redirectTarget || destination);
        router.refresh();
      }
    } catch (err: any) {
      setErrorMsg(err.message || "Authentication failed");
    } finally {
      setFormLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-gradient-to-b from-amber-50/60 to-orange-100/40 flex flex-col justify-center py-12 px-4 sm:px-6 lg:px-8">
      <div className="sm:mx-auto sm:w-full sm:max-w-md text-center">
        <div className="inline-flex items-center justify-center w-14 h-14 rounded-2xl bg-amber-600 text-white shadow-lg shadow-amber-600/30 mb-4">
          <Store className="w-8 h-8" />
        </div>
        <h2 className="text-3xl font-extrabold text-stone-900 tracking-tight">
          Order Seedha <span className="text-amber-600">2.0</span>
        </h2>
        <p className="mt-2 text-sm text-stone-600">
          Nagpur Pilot Grocery Ordering & Kirana Operations Platform
        </p>
      </div>

      <div className="mt-8 sm:mx-auto sm:w-full sm:max-w-xl">
        {errorMsg && (
          <div className="mb-4 p-4 rounded-xl bg-red-50 border border-red-200 text-red-700 text-sm flex items-start gap-3">
            <AlertCircle className="w-5 h-5 flex-shrink-0 mt-0.5 text-red-500" />
            <div>
              <p className="font-semibold">Authentication Error</p>
              <p>{errorMsg}</p>
            </div>
          </div>
        )}

        {successMsg && (
          <div className="mb-4 p-4 rounded-xl bg-green-50 border border-green-200 text-green-700 text-sm flex items-start gap-3">
            <ShieldCheck className="w-5 h-5 flex-shrink-0 mt-0.5 text-green-500" />
            <p>{successMsg}</p>
          </div>
        )}

        {/* 1-Click Demo Personas */}
        <div className="bg-white py-6 px-6 shadow-sm rounded-2xl border border-stone-200 mb-6">
          <div className="flex items-center gap-2 mb-4">
            <KeyRound className="w-5 h-5 text-amber-600" />
            <h3 className="text-base font-bold text-stone-900">
              Instant 1-Click Demo Personas
            </h3>
          </div>
          <p className="text-xs text-stone-500 mb-4">
            Select a verified synthetic persona from the Nagpur pilot to test role-specific workflows immediately:
          </p>

          <div className="grid grid-cols-1 gap-3">
            {/* Merchant Persona */}
            <button
              onClick={() => handleDemoLogin("merchant")}
              disabled={loadingPersona !== null}
              className="flex items-center justify-between p-4 rounded-xl border-2 border-stone-200 hover:border-amber-600 hover:bg-amber-50/50 transition-all text-left group disabled:opacity-50"
            >
              <div className="flex items-center gap-3.5">
                <div className="w-10 h-10 rounded-xl bg-amber-100 text-amber-800 flex items-center justify-center font-bold">
                  <Store className="w-5 h-5" />
                </div>
                <div>
                  <div className="font-bold text-stone-900 group-hover:text-amber-700 flex items-center gap-2">
                    Ramesh-ji (Merchant)
                    <span className="text-[11px] font-semibold bg-amber-100 text-amber-800 px-2 py-0.5 rounded-full">
                      Owner
                    </span>
                  </div>
                  <p className="text-xs text-stone-500">
                    Shree Ganesh Kirana • Dharampeth, Nagpur
                  </p>
                </div>
              </div>
              <div>
                {loadingPersona === "merchant" ? (
                  <Loader2 className="w-5 h-5 animate-spin text-amber-600" />
                ) : (
                  <ArrowRight className="w-5 h-5 text-stone-400 group-hover:text-amber-600 transition-colors" />
                )}
              </div>
            </button>

            {/* Customer Persona */}
            <button
              onClick={() => handleDemoLogin("customer")}
              disabled={loadingPersona !== null}
              className="flex items-center justify-between p-4 rounded-xl border-2 border-stone-200 hover:border-emerald-600 hover:bg-emerald-50/50 transition-all text-left group disabled:opacity-50"
            >
              <div className="flex items-center gap-3.5">
                <div className="w-10 h-10 rounded-xl bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold">
                  <ShoppingBag className="w-5 h-5" />
                </div>
                <div>
                  <div className="font-bold text-stone-900 group-hover:text-emerald-700 flex items-center gap-2">
                    Priya Sharma (Customer)
                    <span className="text-[11px] font-semibold bg-emerald-100 text-emerald-800 px-2 py-0.5 rounded-full">
                      Buyer
                    </span>
                  </div>
                  <p className="text-xs text-stone-500">
                    Dharampeth Resident • Packaged & Loose Grocery Buyer
                  </p>
                </div>
              </div>
              <div>
                {loadingPersona === "customer" ? (
                  <Loader2 className="w-5 h-5 animate-spin text-emerald-600" />
                ) : (
                  <ArrowRight className="w-5 h-5 text-stone-400 group-hover:text-emerald-600 transition-colors" />
                )}
              </div>
            </button>

            {/* Admin Persona */}
            <button
              onClick={() => handleDemoLogin("admin")}
              disabled={loadingPersona !== null}
              className="flex items-center justify-between p-4 rounded-xl border-2 border-stone-200 hover:border-blue-600 hover:bg-blue-50/50 transition-all text-left group disabled:opacity-50"
            >
              <div className="flex items-center gap-3.5">
                <div className="w-10 h-10 rounded-xl bg-blue-100 text-blue-800 flex items-center justify-center font-bold">
                  <ShieldCheck className="w-5 h-5" />
                </div>
                <div>
                  <div className="font-bold text-stone-900 group-hover:text-blue-700 flex items-center gap-2">
                    Pilot Lead (Admin)
                    <span className="text-[11px] font-semibold bg-blue-100 text-blue-800 px-2 py-0.5 rounded-full">
                      Ops Lead
                    </span>
                  </div>
                  <p className="text-xs text-stone-500">
                    Nagpur Cluster Governance & 15-Min Expiry Analytics
                  </p>
                </div>
              </div>
              <div>
                {loadingPersona === "admin" ? (
                  <Loader2 className="w-5 h-5 animate-spin text-blue-600" />
                ) : (
                  <ArrowRight className="w-5 h-5 text-stone-400 group-hover:text-blue-600 transition-colors" />
                )}
              </div>
            </button>
          </div>
        </div>

        {/* Regular Email/Password Form */}
        <div className="bg-white py-6 px-6 shadow-sm rounded-2xl border border-stone-200">
          <div className="flex justify-between items-center mb-4 border-b pb-3">
            <h4 className="text-sm font-bold text-stone-800">
              {isSignUp ? "Create Custom Customer Account" : "Sign In With Email"}
            </h4>
            <button
              type="button"
              onClick={() => {
                setIsSignUp(!isSignUp);
                setErrorMsg(null);
                setSuccessMsg(null);
              }}
              className="text-xs text-amber-600 font-semibold hover:underline"
            >
              {isSignUp ? "Already have an account? Sign In" : "Need an account? Sign Up"}
            </button>
          </div>

          <form onSubmit={handleEmailAuth} className="space-y-4">
            {isSignUp && (
              <div>
                <label className="block text-xs font-semibold text-stone-700 mb-1">
                  Full Name
                </label>
                <input
                  type="text"
                  required
                  value={fullName}
                  onChange={(e) => setFullName(e.target.value)}
                  placeholder="e.g. Ramesh Kumar"
                  className="w-full px-3 py-2 text-sm border border-stone-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-amber-500"
                />
              </div>
            )}

            <div>
              <label className="block text-xs font-semibold text-stone-700 mb-1">
                Email Address
              </label>
              <input
                type="email"
                required
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                placeholder="name@example.com"
                className="w-full px-3 py-2 text-sm border border-stone-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-amber-500"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-stone-700 mb-1">
                Password
              </label>
              <input
                type="password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••"
                className="w-full px-3 py-2 text-sm border border-stone-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-amber-500"
              />
            </div>

            <button
              type="submit"
              disabled={formLoading}
              className="w-full py-2.5 px-4 bg-stone-900 hover:bg-stone-800 text-white text-sm font-semibold rounded-lg shadow transition-colors flex items-center justify-center gap-2 disabled:opacity-50"
            >
              {formLoading && <Loader2 className="w-4 h-4 animate-spin" />}
              {isSignUp ? "Create Customer Account" : "Sign In"}
            </button>
          </form>
        </div>
      </div>
    </div>
  );
}

export default function LoginPage() {
  return (
    <Suspense
      fallback={
        <div className="min-h-screen bg-stone-50 flex items-center justify-center">
          <Loader2 className="w-8 h-8 animate-spin text-amber-600" />
        </div>
      }
    >
      <LoginForm />
    </Suspense>
  );
}
