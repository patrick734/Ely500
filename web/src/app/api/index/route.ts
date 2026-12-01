import { NextResponse } from "next/server";
import { getIndexStats } from "@/lib/index.server";

export const dynamic = "force-dynamic";

export async function GET() {
  try {
    return NextResponse.json(await getIndexStats(), { headers: { "cache-control": "public, max-age=10" } });
  } catch (e) {
    console.error("index", e);
    return NextResponse.json({ error: "Couldn't read Elysium right now." }, { status: 502 });
  }
}
