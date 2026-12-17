'use client';
import {createContext,useActionState,useContext,useEffect,useId,useRef,useState,useTransition,type FormEvent,type ReactNode} from 'react';
import {referenceVisibilityIssue,selectionIssue,draftFieldIssue,type Guidance,type GuidanceState} from '../../lib/form-guidance';
import styles from './form-guidance.module.css';

type Control=HTMLInputElement|HTMLSelectElement|HTMLTextAreaElement|HTMLButtonElement;
type ActiveIssue={message:string;target:HTMLElement|null};
const Context=createContext<((issue:ActiveIssue)=>void)|null>(null);
export function useFormGuidance(){const show=useContext(Context);if(!show)throw Error('Form guidance provider missing');return show;}
function controlLabel(el:Control){return el.labels?.[0]?.textContent?.trim().replace(/\s+/g,' ').slice(0,180)||el.getAttribute('aria-label')||el.name.replaceAll('_',' ')||'this field';}
function nativeIssue(el:Control){
 const label=controlLabel(el);
 if(el.validity.valueMissing)return el instanceof HTMLInputElement&&el.type==='checkbox'?'Review and tick the required confirmation: '+label:'Complete the required field: '+label+'.';
 return 'Check '+label+'. '+el.validationMessage;
}
function isControl(el:unknown):el is Control{return el instanceof HTMLInputElement||el instanceof HTMLSelectElement||el instanceof HTMLTextAreaElement||el instanceof HTMLButtonElement;}
export function FormGuidanceProvider({children}:{children:ReactNode}){
 const [issue,setIssue]=useState<ActiveIssue|null>(null),dialog=useRef<HTMLDialogElement>(null),highlight=useRef<HTMLElement|null>(null),firstInvalid=useRef<Control|null>(null),title=useId(),description=useId();
 function clearHighlight(){if(highlight.current){highlight.current.removeAttribute('data-guide-highlight');highlight.current=null;}}
 function show(next:ActiveIssue){clearHighlight();setIssue(next);}
 useEffect(()=>{
  function invalid(event:Event){
   if(!isControl(event.target)||!event.target.form)return;
   event.preventDefault();if(firstInvalid.current)return;firstInvalid.current=event.target;
   // Browsers dispatch one invalid event for every missing required field. Only guide to the first.
   queueMicrotask(()=>{const el=firstInvalid.current;firstInvalid.current=null;if(el){clearHighlight();setIssue({message:nativeIssue(el),target:el});}});
  }
  document.addEventListener('invalid',invalid,true);return()=>document.removeEventListener('invalid',invalid,true);
 },[]);
 useEffect(()=>{if(issue&&dialog.current&&!dialog.current.open)dialog.current.showModal();},[issue]);
 function goToStep(){
  const target=issue?.target;setIssue(null);
  requestAnimationFrame(()=>{if(!target?.isConnected)return;
   for(let parent=target.parentElement;parent;parent=parent.parentElement){if(parent instanceof HTMLDetailsElement)parent.open=true;}
   target.setAttribute('data-guide-highlight','true');highlight.current=target;
   target.scrollIntoView({block:'center',behavior:'auto'});target.focus({preventScroll:true});
   if(target instanceof HTMLTextAreaElement||(target instanceof HTMLInputElement&&['text','search','tel','url','password'].includes(target.type)))target.select();
   const remove=()=>{target.removeAttribute('data-guide-highlight');if(highlight.current===target)highlight.current=null;};
   target.addEventListener('input',remove,{once:true});target.addEventListener('change',remove,{once:true});target.addEventListener('blur',remove,{once:true});
  });
 }
 return <Context.Provider value={show}>{children}<dialog ref={dialog} role="alertdialog" aria-modal="true" aria-labelledby={title} aria-describedby={description} className={styles.dialog} onClose={goToStep}><div className={styles.icon} aria-hidden="true">!</div><h2 id={title}>Complete the required step</h2><p id={description}>{issue?.message}</p><button type="button" onClick={()=>dialog.current?.close()} autoFocus>{issue?.target?'Go to required step':'Continue'}</button></dialog></Context.Provider>;
}
function fieldTarget(form:HTMLFormElement,target:string,fallbackId?:string):HTMLElement|null{
 if(target==='selection'){
  const bulk=form.closest('[data-catalogue-selection]')?.querySelector<HTMLButtonElement>('[data-catalogue-select-all]');
  if(bulk&&!bulk.disabled)return bulk;
  const first=form.closest('[data-catalogue-selection]')?.querySelector<HTMLInputElement>('[data-catalogue-row]:not(:disabled)');
  return first??(fallbackId?document.getElementById(fallbackId):null);
 }
 if(target==='form')return form.querySelector<HTMLElement>('button[type="submit"]:not(:disabled),button:not([type]):not(:disabled)');
 const el=form.elements.namedItem(target);return isControl(el)&&el.type!=='hidden'&&!el.disabled?el:(fallbackId?document.getElementById(fallbackId):null);
}
type GuidedAction=(previous:GuidanceState,data:FormData)=>Promise<GuidanceState>;
export default function GuidedForm({action,children,id,className,selectionField,referenceVisibility=false,commercialDraft=false,fallbackId}:{action:GuidedAction;children:ReactNode;id?:string;className?:string;selectionField?:string;referenceVisibility?:boolean;commercialDraft?:boolean;fallbackId?:string}){
 const show=useFormGuidance(),form=useRef<HTMLFormElement>(null);
 const [state,dispatch,pending]=useActionState(action,null as GuidanceState);
 const [,startTransition]=useTransition();
 function report(issue:Guidance){if(form.current)show({message:issue.message,target:fieldTarget(form.current,issue.target,fallbackId)});}
 useEffect(()=>{if(state)report(state);},[state]);
 function submit(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(pending)return;
  const el=event.currentTarget,submitter=(event.nativeEvent as SubmitEvent).submitter;
  const data=new FormData(el,submitter);
  // Match the server checks, including the difference between hiding and publishing.
  const missing=referenceVisibility?referenceVisibilityIssue(data.getAll('id').map(String),String(data.get('mode')??''),String(data.get('confirm')??'')):selectionField?selectionIssue(data.getAll(selectionField).length):null;
  if(missing){report(missing);return;}
  if(commercialDraft){const invalidDraft=draftFieldIssue(Object.fromEntries(Array.from(data.entries(),([k,v])=>[k,String(v)])));if(invalidDraft){report(invalidDraft);return;}}
  const invalid=Array.from(el.elements).find(x=>isControl(x)&&x.willValidate&&!x.validity.valid);
  if(isControl(invalid)){show({message:nativeIssue(invalid),target:invalid});return;}
  // Dispatch manually: a returned validation response must not reset the user's draft values.
  startTransition(()=>dispatch(data));
 }
 return <form id={id} className={className} ref={form} action={dispatch} onSubmit={submit} noValidate aria-busy={pending}>{children}{pending&&<span className={styles.pending} role="status">Saving…</span>}</form>;
}
