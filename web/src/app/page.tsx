import { Basket } from "@/components/basket";
import { Contracts } from "@/components/contracts";
import { Footer } from "@/components/footer";
import { Header } from "@/components/header";
import { Hero } from "@/components/hero";
import { MintPanel } from "@/components/mint";

export default function Home() {
  return (
    <div id="top">
      <Header />
      <main className="mx-auto max-w-[1240px] space-y-4 px-4 pb-16 sm:px-6">
        <Hero />
        <MintPanel />
        <Basket />
        <Contracts />
      </main>
      <Footer />
    </div>
  );
}
