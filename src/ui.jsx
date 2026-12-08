import React from 'react';
import { ClipboardList, X } from 'lucide-react';

export function Modal({title,onClose,children}){return <div className="modal-backdrop" onMouseDown={e=>{if(e.target===e.currentTarget)onClose()}}><div className="modal"><div className="modal-head"><h2>{title}</h2><button onClick={onClose}><X/></button></div><div className="modal-body">{children}</div></div></div>}
export function Field({label,children,wide=false,required=false}){return <label className={`field ${wide?'wide':''}`}><span>{label}{required&&<i> *</i>}</span>{children}</label>}
export function PageHeading({eyebrow,title,desc,children}){return <div className="page-heading"><div><div className="eyebrow">{eyebrow}</div><h1>{title}</h1><p>{desc}</p></div><div className="heading-actions">{children}</div></div>}
export function Empty({text}){return <div className="empty"><ClipboardList size={27}/><p>{text}</p></div>}
