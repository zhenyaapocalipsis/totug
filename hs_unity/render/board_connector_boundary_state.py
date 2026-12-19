"""Typed conditional geometry keys for connector boundary inventories.

A fixed-exterior optimum is never a certificate for an unresolved exterior.
Unknown exterior strokes/marker positions are variables, not cached obstacles.
Actual cut coordinates, heading, native graph, C8 provenance and fixed ink
remain in the signature. These keys do not certify a complete board.
"""
from collections import Counter
import json

from board_connector_requirements import token
from board_connector_sector_joint_boundary import obligations
from board_connector_c8_policy import is_c8_ring

METRICS=('city_gap','ring_gap','ring_city_gap','city_trace_gap',
         'parallel_trace_gap','ring_trace_gap','city_corner_gap')


def point(value,view,flip):
    assert len(value)==2 and all(int(v)==v for v in value)
    x,y=map(int,value)
    return [int(view['size'][0])-1-x,int(view['size'][1])-1-y] if flip else [x,y]


def flat_path(flat,view,flip):
    assert len(flat)%2==0
    return [v for i in range(0,len(flat),2) for v in point(flat[i:i+2],view,flip)]


def reverse(flat):
    return [v for i in range(len(flat)-2,-1,-2) for v in flat[i:i+2]]


def rect(value,view,flip):
    x,y,w,h=value
    assert all(int(v)==v for v in value)
    return [int(view['size'][0]-x-w),int(view['size'][1]-y-h),int(w),int(h)] if flip else list(map(int,value))


def cut_records(view,flip):
    """The cut includes the straight entry direction, not its old detour."""
    result=[]
    for socket,gate in sorted(view['ports'].items()):
        incident=[i for i,ends in enumerate(view['trace_ends']) if socket in ends]
        if len(incident)!=1:raise ValueError(('Cut must have one retained half-edge',socket))
        edge=incident[0];path=view['traces'][edge]
        if view['trace_ends'][edge][0]==socket:path=reverse(path)
        if len(path)<4 or path[-2:]!=gate:raise ValueError(('Cut lacks its exact prepared endpoint',socket))
        at=point(gate,view,flip);previous=point(path[-4:-2],view,flip)
        dx,dy=at[0]-previous[0],at[1]-previous[1]
        if (dx==0)==(dy==0):raise ValueError(('Technical cut must have a cardinal straight entry',socket))
        heading=[(dx>0)-(dx<0),(dy>0)-(dy<0)]
        result.append([socket,at,heading,sorted(view['trace_ends'][edge])])
    return result


def describe(source,mode):
    if mode not in ('fixed_exterior','unresolved_exterior'):raise ValueError(mode)
    view,chain=source['drawing'],source['chain'];own=set(map(int,chain['edges']))
    nodes=set(view['sites']) | set(view['rings']) | set(view['ports'])
    if any(len(ends)!=2 or not set(ends)<=nodes for ends in view['trace_ends']):
        raise ValueError('Boundary graph contains an unknown endpoint')
    if len(own)!=len(chain['nodes'])-1 or len(own)!=len(chain['edges']):
        raise ValueError('Boundary chain must retain each native edge once')
    for i,edge in enumerate(chain['edges']):
        if sorted(view['trace_ends'][int(edge)])!=sorted(chain['nodes'][i:i+2]):
            raise ValueError('Boundary chain does not match the retained native graph')
    for node,p in view['rings'].items():
        if node not in view['slots'] or [view['slots'][node]['x'],view['slots'][node]['y']]!=p:
            raise ValueError('Boundary ring and its slot disagree')
    pending=obligations(view,chain)
    unknown_edges=set(pending['pending_edges']) if mode=='unresolved_exterior' else set()
    moving=set(chain['nodes'][1:-1])
    if mode=='unresolved_exterior':moving.update(pending['movable_rings'])
    degrees=Counter(node for ends in view['trace_ends'] for node in ends)
    diagonal=tuple(sorted(view.get('short_diagonal_ring_nodes',())))
    if any(not is_c8_ring(node) or degrees[node]!=5 for node in diagonal):
        raise ValueError('A diagonal permission requires the actual retained degree-five C8 node')
    graph=sorted(sorted(ends) for ends in view['trace_ends'] if ends)
    candidates=[]
    for flip in (False,True):
        fixed=[]
        for i,ends in enumerate(view['trace_ends']):
            if not ends or i in own or i in unknown_edges:continue
            names=list(ends);path=flat_path(view['traces'][i],view,flip)
            if names[0]>names[1]:names.reverse();path=reverse(path)
            fixed.append([names,path])
        fixed.sort()
        for backwards in (False,True):
            payload=dict(schema=1,kind=mode,size=list(map(int,view['size'])),
                frame=rect(view['frame_bounds'],view,flip),
                metrics={name:int(view[name]) for name in METRICS},
                normal_city_entries=bool(view.get('normal_city_entries',False)),
                cities=[[node,rect(site['rect'],view,flip)] for node,site in sorted(view['sites'].items())],
                known_rings=[[node,point(p,view,flip)] for node,p in sorted(view['rings'].items()) if node not in moving],
                native_graph=graph,retained_degrees=sorted(degrees.items()),
                c8_fifth_entry_nodes=diagonal,
                chain_nodes=list(reversed(chain['nodes'])) if backwards else list(chain['nodes']),
                variable_ring_nodes=sorted(moving),fixed_roads=fixed,cuts=cut_records(view,flip))
            if mode=='unresolved_exterior':
                payload['unresolved_chains']=sorted(
                    [item['socket'],item['anchor'],item['nodes'],item['movable_rings']] for item in pending['chains'])
            text=json.dumps(payload,sort_keys=True,separators=(',',':'))
            candidates.append((text,flip,backwards,payload))
    _,flip,backwards,payload=min(candidates,key=lambda row:row[0])
    return dict(key=token(payload),payload=payload,half_turn=flip,reversed_chain=backwards,
                equivalence_scope='identical conditional fragment geometry; native node identities retained',
                conditional_only=True,requires_complete_union_validation=True,
                certifies_exterior_completion=False,certifies_whole_bank=False)


def require_same_kind(a,b):
    if a['payload']['kind']!=b['payload']['kind']:
        raise ValueError('A fixed-exterior proof cannot close an unresolved-exterior boundary')
    return a['key']==b['key']
