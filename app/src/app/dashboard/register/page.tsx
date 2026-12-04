import type { Metadata } from "next";
import { RegisterForm } from "@/components/dashboard/RegisterForm";
import { PageHeader } from "@/components/dashboard/ui";

export const metadata: Metadata = { title: "Register · nothief" };

export default function RegisterPage() {
  return (
    <div className="flex flex-col gap-12">
      <PageHeader title="Register a token">
        <p>
          Register a token you hold on Base Sepolia. If its bridge trust changes, your tokens are swapped to USDC and the
          USDC lands in your own wallet. Your tokens stay with you until then.
        </p>
      </PageHeader>
      <RegisterForm />
    </div>
  );
}
