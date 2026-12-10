import { Calculator } from "./calculator";

export const dynamic = "force-dynamic";

export default function Page() {
  const today = new Date().toISOString().slice(0, 10);
  return <Calculator initialDate={today} />;
}
