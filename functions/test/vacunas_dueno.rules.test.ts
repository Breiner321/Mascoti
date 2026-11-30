/**
 * Reglas de las vacunas registradas por el dueño (Cambio 8):
 * pets/{petId}/vacunasDueno y su recordatorio vacunasProgramadas/dueno_{id}.
 * Requieren el emulador:
 *   cd functions && npm run test:rules
 * Con `npm test` (sin emulador) se omiten automáticamente.
 */
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  deleteDoc,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  writeBatch,
} from "firebase/firestore";
import { afterAll, beforeAll, beforeEach, describe, it } from "vitest";

const conEmulador = Boolean(process.env.FIRESTORE_EMULATOR_HOST);

const aplicada = Timestamp.fromDate(new Date("2026-03-10T05:00:00Z"));
const proxima = Timestamp.fromDate(new Date("2027-03-10T05:00:00Z"));

const vacuna = (extra: Record<string, unknown> = {}) => ({
  ownerUid: "ana",
  nombre: "Rabia",
  fechaAplicacion: aplicada,
  frecuenciaMeses: 12,
  fechaProximaDosis: proxima,
  createdAt: serverTimestamp(),
  ...extra,
});

const programada = (extra: Record<string, unknown> = {}) => ({
  petId: "p1",
  ownerUid: "ana",
  origen: "dueno",
  vacunaId: "v1",
  vacuna: "Rabia",
  fechaProximaDosis: proxima,
  notificado: false,
  createdAt: serverTimestamp(),
  ...extra,
});

type Db = Parameters<typeof writeBatch>[0];

/** Vacuna y recordatorio en el mismo lote, como la app. */
function crearJuntos(db: Db, v = vacuna(), r: Record<string, unknown> | null = programada()) {
  const lote = writeBatch(db);
  lote.set(doc(db, "pets/p1/vacunasDueno/v1"), v);
  if (r) lote.set(doc(db, "vacunasProgramadas/dueno_v1"), r);
  return lote.commit();
}

describe.skipIf(!conEmulador)("firestore.rules: vacunas del dueño (Cambio 8)", () => {
  let env: RulesTestEnvironment;
  const ana = () => env.authenticatedContext("ana").firestore() as unknown as Db;
  const beto = () => env.authenticatedContext("beto").firestore() as unknown as Db;
  const como = (uid: string) => env.authenticatedContext(uid).firestore() as unknown as Db;

  beforeAll(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-mascoti-vacunas-dueno",
      firestore: { rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8") },
    });
  });

  afterAll(async () => {
    await env?.cleanup();
  });

  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "users/ana"), { role: "dueno", estado: "activo" });
      await setDoc(doc(db, "users/beto"), { role: "dueno", estado: "activo" });
      await setDoc(doc(db, "users/sus"), { role: "dueno", estado: "suspendido" });
      await setDoc(doc(db, "users/vet"), { role: "clinica", estado: "activo", clinicId: "c1" });
      await setDoc(doc(db, "pets/p1"), {
        ownerUid: "ana",
        nombre: "Luna",
        especie: "perro",
        clinicasAutorizadas: ["c1"],
      });
    });
  });

  it("el dueño registra una vacuna con su recordatorio y la lee", async () => {
    await assertSucceeds(crearJuntos(ana()));
    await assertSucceeds(getDoc(doc(ana(), "pets/p1/vacunasDueno/v1")));
    await assertSucceeds(getDoc(doc(ana(), "vacunasProgramadas/dueno_v1")));
  });

  it("sin frecuencia no lleva próxima dosis ni recordatorio", async () => {
    await assertSucceeds(crearJuntos(ana(), vacuna({ frecuenciaMeses: null, fechaProximaDosis: null }), null));
    await assertFails(crearJuntos(ana(), vacuna({ frecuenciaMeses: null })));
  });

  it("rechaza datos inválidos", async () => {
    // Frecuencia fuera de la lista, próxima dosis antes de la aplicación,
    // aplicación en el futuro, nombre corto, notas largas, campos extra.
    await assertFails(crearJuntos(ana(), vacuna({ frecuenciaMeses: 5 })));
    await assertFails(crearJuntos(ana(), vacuna({ fechaProximaDosis: aplicada })));
    await assertFails(crearJuntos(ana(), vacuna({
      fechaAplicacion: Timestamp.fromDate(new Date(Date.now() + 86_400_000)),
      fechaProximaDosis: Timestamp.fromDate(new Date(Date.now() + 400 * 86_400_000)),
    })));
    await assertFails(crearJuntos(ana(), vacuna({ nombre: "R" })));
    await assertFails(crearJuntos(ana(), vacuna({ notas: "x".repeat(201) })));
    await assertFails(crearJuntos(ana(), vacuna({ lote: "A1" })));
  });

  it("el recordatorio debe coincidir con la vacuna", async () => {
    await assertFails(crearJuntos(ana(), vacuna(), programada({ vacuna: "Moquillo" })));
    await assertFails(crearJuntos(ana(), vacuna(), programada({ fechaProximaDosis: aplicada })));
    await assertFails(crearJuntos(ana(), vacuna(), programada({ notificado: true })));
    // Sin la vacuna no hay recordatorio.
    await assertFails(setDoc(doc(ana(), "vacunasProgramadas/dueno_v1"), programada()));
  });

  it("otro dueño, una cuenta suspendida o una clínica no la escriben ni la leen", async () => {
    await assertFails(crearJuntos(beto(), vacuna({ ownerUid: "beto" }), programada({ ownerUid: "beto" })));
    await assertFails(crearJuntos(como("sus")));
    await assertFails(crearJuntos(como("vet")));
    await assertSucceeds(crearJuntos(ana()));
    await assertFails(getDoc(doc(beto(), "pets/p1/vacunasDueno/v1")));
    await assertFails(getDoc(doc(env.authenticatedContext("vet").firestore(), "pets/p1/vacunasDueno/v1")));
    await assertFails(getDoc(doc(beto(), "vacunasProgramadas/dueno_v1")));
  });

  it("el dueño la corrige (con su recordatorio) y la borra", async () => {
    await assertSucceeds(crearJuntos(ana()));
    const nueva = Timestamp.fromDate(new Date("2026-09-10T05:00:00Z"));
    const db = ana();
    const lote = writeBatch(db);
    lote.update(doc(db, "pets/p1/vacunasDueno/v1"), {
      frecuenciaMeses: 6,
      fechaProximaDosis: nueva,
      updatedAt: serverTimestamp(),
    });
    lote.set(doc(db, "vacunasProgramadas/dueno_v1"), programada({ fechaProximaDosis: nueva }));
    await assertSucceeds(lote.commit());

    // createdAt y ownerUid no cambian.
    await assertFails(updateDoc(doc(ana(), "pets/p1/vacunasDueno/v1"), {
      ownerUid: "beto",
      updatedAt: serverTimestamp(),
    }));

    await assertSucceeds(deleteDoc(doc(ana(), "vacunasProgramadas/dueno_v1")));
    await assertSucceeds(deleteDoc(doc(ana(), "pets/p1/vacunasDueno/v1")));
  });

  it("el dueño no toca los recordatorios de la clínica", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "vacunasProgramadas/r1_0"), {
        petId: "p1",
        ownerUid: "ana",
        clinicId: "c1",
        recordId: "r1",
        vacuna: "Rabia",
        fechaProximaDosis: proxima,
        notificado: false,
        createdAt: Timestamp.now(),
      });
    });
    await assertSucceeds(getDoc(doc(ana(), "vacunasProgramadas/r1_0")));
    await assertFails(deleteDoc(doc(ana(), "vacunasProgramadas/r1_0")));
    await assertFails(updateDoc(doc(ana(), "vacunasProgramadas/r1_0"), { fechaProximaDosis: aplicada }));
  });
});
