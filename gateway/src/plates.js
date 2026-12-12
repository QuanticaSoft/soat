const BOLIVIAN_PLATE = /^\d{3,4}[A-Z]{3}$/;

// La IA o el usuario pueden mandar espacios, guiones o minúsculas; solo se
// acepta lo que tiene forma de placa boliviana para no guardar basura.
export function normalizePlate(raw) {
  const plate = String(raw ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  return BOLIVIAN_PLATE.test(plate) ? plate : null;
}
