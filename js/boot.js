// Sambungan ke Supabase: ambil data toko, lalu jalankan aplikasi
let TOKEN = "";
const tokenBaru = () => [...crypto.getRandomValues(new Uint8Array(16))].map(v => v.toString(16).padStart(2, "0")).join("");
function setToken(t) { TOKEN = t; try { localStorage.setItem("ik_token", t) } catch (e) {} }
try { TOKEN = localStorage.getItem("ik_token") || "" } catch (e) {}
if (!/^[a-f0-9]{32}$/.test(TOKEN)) setToken(tokenBaru());

async function rpc(fungsi, isi) {
  const h = { "Content-Type": "application/json", apikey: SUPABASE_KEY };
  if (SUPABASE_KEY.startsWith("eyJ")) h.Authorization = "Bearer " + SUPABASE_KEY; // anon key lama
  const r = await fetch(`${SUPABASE_URL.replace(/\/+$/, "")}/rest/v1/rpc/${fungsi}`, { method: "POST", headers: h, body: JSON.stringify(isi) });
  if (!r.ok) throw new Error(`Supabase ${r.status}: ${(await r.text()).slice(0, 200)}`);
  return r.json();
}

(async () => {
  try {
    if (/GANTI/.test(SUPABASE_URL + SUPABASE_KEY)) throw new Error("Isi SUPABASE_URL dan SUPABASE_KEY di js/config.js");
    const d = await rpc("ik_data", { p_token: TOKEN });
    if (d.pesan) throw new Error(d.pesan);
    window.SRV = { ...d, kontak: TOKO };
    const s = document.createElement("script");
    s.src = "js/app.js";
    document.body.append(s);
  } catch (e) {
    const p = document.createElement("p");
    p.setAttribute("role", "alert");
    p.style.cssText = "margin:0;padding:14px 16px;background:#b42318;color:#fff;text-align:center";
    p.textContent = "Toko belum tersambung ke database. " + e.message;
    document.body.prepend(p);
  }
})();
