import { Calculator } from "../calculator";

export const dynamic = "force-dynamic";

export const metadata = {
  title: "Address lookup",
};

export default function AddressPage() {
  const today = new Date().toISOString().slice(0, 10);
  return <Calculator initialDate={today} />;
}
