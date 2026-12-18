'use client';
import {useMemo, useState} from 'react';

export type PickItem = {value: string; label: string; note?: string; group?: string};

/* Bulk selection with a search box and select-all per group, so 169 models can be chosen in a
   couple of clicks rather than one at a time. The selection is submitted as newline-separated
   values, which keeps the server action simple and avoids a 169-field form post. */
export default function CommissioningPicker({
  items, name, action, submitLabel, categories,
}: {items: PickItem[]; name: string; action: (form: FormData) => void; submitLabel: string; categories?:{id:string;name:string}[]}) {
  const [chosen, setChosen] = useState<Set<string>>(new Set());
  const [query, setQuery] = useState('');

  const groups = useMemo(() => {
    const term = query.trim().toLowerCase();
    const map = new Map<string, PickItem[]>();
    for (const item of items) {
      if (term && !`${item.label} ${item.note ?? ''}`.toLowerCase().includes(term)) continue;
      const key = item.group ?? 'All';
      map.set(key, [...(map.get(key) ?? []), item]);
    }
    return [...map.entries()].sort((a, b) => a[0].localeCompare(b[0]));
  }, [items, query]);

  const visible = groups.flatMap(([, list]) => list);
  const toggle = (value: string) => setChosen(current => {
    const next = new Set(current);
    next.has(value) ? next.delete(value) : next.add(value);
    return next;
  });
  const setMany = (list: PickItem[], on: boolean) => setChosen(current => {
    const next = new Set(current);
    for (const item of list) on ? next.add(item.value) : next.delete(item.value);
    return next;
  });

  return <form action={action} className="pt-commission-picker">
    <input type="hidden" name={name} value={[...chosen].join('\n')}/>

    {categories&&<label>Shop category for the selected models
      <select name="category" required defaultValue="">
       <option value="">Choose category…</option>
       {categories.map(c=><option key={c.id} value={c.id}>{c.name}</option>)}
      </select>
    </label>}
    <div className="pt-commission-controls">
      <input type="search" value={query} onChange={e => setQuery(e.target.value)}
        placeholder={`Search ${items.length} items`} aria-label="Search"/>
      <button type="button" onClick={() => setMany(visible, true)}>{query.trim()?'Select all matches':name==='keys'?'Select all models':'Select all shown'} ({visible.length})</button>
      <button type="button" onClick={() => setChosen(new Set())}>Clear</button>
      <strong>{chosen.size} selected</strong>
    </div>

    <div className="pt-commission-groups">
      {groups.map(([group, list]) => <fieldset key={group}>
        <legend>
          {group} <small>{list.length}</small>
          <button type="button" onClick={() => setMany(list, true)}>all</button>
          <button type="button" onClick={() => setMany(list, false)}>none</button>
        </legend>
        {list.map(item => <label key={item.value}>
          <input type="checkbox" checked={chosen.has(item.value)} onChange={() => toggle(item.value)}/>
          <span><strong>{item.label}</strong>{item.note && <small>{item.note}</small>}</span>
        </label>)}
      </fieldset>)}
      {!visible.length && <p>Nothing matches that search.</p>}
    </div>

    <button className="pt-commission-submit" disabled={chosen.size === 0}>
      {submitLabel}{chosen.size ? ` (${chosen.size})` : ''}
    </button>
  </form>;
}
