'use client';
import {createContext,useContext,useState,type ReactNode} from 'react';
import styles from './catalogue-selection.module.css';
type Selection={selected:Set<string>;eligible:Set<string>;toggle:(id:string,checked:boolean)=>void;field:string};
const Context=createContext<Selection|null>(null);
function useSelection(){const value=useContext(Context);if(!value)throw Error('Catalogue selection provider missing');return value;}
export function CatalogueRowCheckbox({id,label}:{id:string;label:string}){const {selected,eligible,toggle}=useSelection();return <input type="checkbox" data-catalogue-row aria-label={label} checked={eligible.has(id)&&selected.has(id)} disabled={!eligible.has(id)} onChange={e=>toggle(id,e.target.checked)}/>;}
export function CatalogueSelectedFields(){const {selected,eligible,field}=useSelection();return <>{[...selected].filter(id=>eligible.has(id)).map(id=><input key={id} type="hidden" name={field} value={id}/>)}</>;}
export default function CatalogueSelection({children,field,label,total,eligibleIds}:{children:ReactNode;field:string;label:string;total:number;eligibleIds:string[]}){
 const eligible=new Set(eligibleIds);const [selection,setSelection]=useState<Set<string>>(()=>new Set());const selected=new Set([...selection].filter(id=>eligible.has(id)));
 function toggle(id:string,checked:boolean){if(!eligible.has(id))return;setSelection(old=>{const next=new Set(old);if(checked)next.add(id);else next.delete(id);return next;});}
 return <Context.Provider value={{selected,eligible,toggle,field}}><div className={styles.workspace} data-catalogue-selection><div className={styles.toolbar}><div><strong>{label}</strong><span className={styles.count} role="status" aria-live="polite">{selected.size} selected · {eligible.size} selectable · {total} matching</span></div><div className={styles.actions}><button type="button" data-catalogue-select-all disabled={!eligible.size||selected.size===eligible.size} onClick={()=>setSelection(new Set(eligible))}>Select all matching ({eligible.size})</button><button type="button" disabled={!selected.size} onClick={()=>setSelection(new Set())}>Clear selection</button></div></div>{children}</div></Context.Provider>;
}
