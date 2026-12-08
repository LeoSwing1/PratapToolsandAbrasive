
export function employeeInput(input:{name:unknown;email:unknown;department:unknown;password:unknown;confirm:unknown}){
 const name=String(input.name??'').trim(),email=String(input.email??'').trim().toLowerCase(),password=String(input.password??'');
 if(name.length<2||name.length>100||email.length>254||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||input.department!=='operations'||password.length<12||new TextEncoder().encode(password).length>72||input.confirm!=='yes')throw Error('Invalid employee details or authorization');
 return {name,email,password,department:'operations' as const};
}
