/* Pure input rules for guest order tracking. No database or server imports, so these are
   unit-tested directly and reused by both the server lookup and the form. */

/* Normalises an Indian mobile as entered: strips spaces, dashes, +91 and a leading 0.
   Returns '' when the result is not a valid 10-digit Indian mobile. */
export function normaliseMobile(raw:string):string{
 const digits=(raw||'').replace(/\D+/g,'');
 const trimmed=digits.length===12&&digits.startsWith('91')?digits.slice(-10)
  :digits.length===11&&digits.startsWith('0')?digits.slice(1):digits;
 return /^[6-9]\d{9}$/.test(trimmed)?trimmed:'';
}

/* The customer sees the first eight characters of the order id, upper-cased, on every document. */
export function normaliseReference(raw:string):string{
 return (raw||'').trim().replace(/^#/,'').replace(/\s+/g,'').toUpperCase();
}

/* An AWB is digits only; anything else is treated as an order reference. */
export const isAwb=(reference:string)=>/^\d{8,}$/.test(reference);
