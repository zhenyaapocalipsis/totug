"""Independent input-domain checks. No geometry solver, images or fixtures."""
import copy
import ctypes
from itertools import permutations, product
from math import factorial, prod
import unittest

from board_connector_requirements import OUT,DIRS,OPPOSITE,read,digest
from board_connector_sector_manifest import BoundaryInputs,boundary_inventory
from board_connector_selector import Selectors
from board_connector_boundary_state import describe,require_same_kind,point,rect,flat_path
from board_connector_sector_joint_boundary import obligations


def literal_count(req,wires):
    """Independent tile-permutation/rotation counting, no bitmask DP."""
    layout=req['layouts']['4'];needed={slot:set() for slot in layout['variables']}
    for wire in wires:
        needed[wire['a']].add(wire['direction']);needed[wire['b']].add(OPPOSITE[wire['direction']])
    def weights(slot,tile):
        return sum(req['variants'][value]['tile']==tile and needed[slot]<=set(req['variants'][value]['ports'])
                   for value in layout['variables'][slot]['values'])
    result=1;seen=set()
    for slots in layout['all_different'].values():
        seen.update(slots)
        tiles=sorted({req['variants'][value]['tile'] for slot in slots
                      for value in layout['variables'][slot]['values']})
        counts={(slot,tile):weights(slot,tile) for slot in slots for tile in tiles}
        result*=sum(prod(counts[slot,tile] for slot,tile in zip(slots,choice))
                    for choice in permutations(tiles,len(slots)))
    for slot in layout['variables']:
        if slot not in seen:
            result*=sum(needed[slot]<=set(req['variants'][value]['ports'])
                        for value in layout['variables'][slot]['values'])
    return result


class BoundaryInventoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.req=read(OUT/'requirements.json');cls.manifest=read(OUT/'sector_manifest.json')
        cls.proof=read(OUT/'sector_inputs/c8_rebound/native_state_verification.json')
        cls.states=[]
        import json
        path=OUT/cls.proof['states'];assert digest(path)==cls.proof['states_sha256']
        with path.open(encoding='utf-8') as stream:cls.states=[json.loads(line) for line in stream if line.strip()]
        cls.wires={w['id']:w for w in cls.manifest['interfaces'] if w['players']==4}
        cls.boundary_sources=[]
        import board_connector_projected_workspace
        for ordinal in (26,27):
            shard=read(OUT/'sector_inputs/c8_rebound/all_active_contexts'/('inventory_'+str(ordinal)+'.json'))
            for binding in list(shard['contexts'].values())[:3]:
                path=OUT/binding['file'];assert digest(path)==binding['sha256']
                cls.boundary_sources.append(read(path))

    def test_full_four_player_count(self):
        model=BoundaryInputs(self.req)
        self.assertEqual(model.count()[0],4*factorial(6)*factorial(5)*factorial(2)*6**15)

    def test_all_435_activation_counts_independent(self):
        model=BoundaryInputs(self.req);total=literal_count(self.req,())
        singles={key:literal_count(self.req,(wire,)) for key,wire in self.wires.items()}
        checked=0
        for relation in self.manifest['interactions']:
            if relation['players']!=4:continue
            pair=tuple(self.wires[key] for key in relation['interfaces'])
            both=literal_count(self.req,pair);a,b=(singles[w['id']] for w in pair)
            self.assertEqual(model.count(pair)[0],both)
            self.assertEqual(model.patterns(pair),{'00':str(total-a-b+both),'01':str(b-both),
                                                  '10':str(a-both),'11':str(both)})
            checked+=1
        self.assertEqual(checked,435)

    def test_tiny_domain_full_rotation_enumeration(self):
        req=copy.deepcopy(self.req)
        slots=['p','q','r','s'];values=['A1/0','A1/60','A2/0','A2/60','A3/0','A3/60']
        req['layouts']={'4':{'variables':{slot:{'values':values} for slot in slots},
                            'all_different':{'unique':['p','q','r']}}}
        wires=[{'a':'p','b':'q','direction':'N'},{'a':'q','b':'r','direction':'SE'}]
        model=BoundaryInputs(req);counts={key:0 for key in ('00','01','10','11')}
        for row in product(values,repeat=4):
            assigned=dict(zip(slots,row))
            if len({req['variants'][assigned[s]]['tile'] for s in slots[:3]})!=3:continue
            bits=''
            for wire in wires:
                bits+=str(int(wire['direction'] in req['variants'][assigned[wire['a']]]['ports'] and
                              OPPOSITE[wire['direction']] in req['variants'][assigned[wire['b']]]['ports']))
            counts[bits]+=1
        self.assertEqual(model.patterns(tuple(wires)),{key:str(value) for key,value in counts.items()})
        self.assertEqual(model.count()[0],sum(counts.values()))

    def test_all_four_player_native_witnesses_share_one_module(self):
        model=BoundaryInputs(self.req,states=self.states);by_input={}
        for state in self.states:
            if int(state['players'])==4:
                by_input.setdefault((state['slot'],state['tile'],int(state['rotation']),int(state['mask'])),state)
        selector=Selectors(self.req);checked=0
        for state in self.states:
            if int(state['players'])!=4:continue
            values=state['witness'];masks=selector.masks(4,values)
            selected={slot:by_input[slot,self.req['variants'][value]['tile'],
                                   self.req['variants'][value]['rotation'],masks[slot]]
                      for slot,value in values.items()}
            selected[state['slot']]=state
            self.assertTrue(model.validate_modules(selected));checked+=1
        self.assertGreater(checked,0)
        bad=copy.deepcopy(selected);slot=next(iter(bad));bad[slot]['mask'] ^= 1
        self.assertFalse(model.validate_modules(bad))
        bad=copy.deepcopy(selected);slot=next(s for s in bad if bad[s]['exits'])
        direction=next(iter(bad[slot]['exits']));bad[slot]['exits'][direction]='forged-other-body-exit'
        self.assertFalse(model.validate_modules(bad))

    def test_counts_never_certify_geometric_equivalence_or_completion(self):
        data=boundary_inventory(self.req,self.manifest,self.states,self.proof)
        self.assertTrue(data['complete_logical_input_contract'])
        self.assertFalse(data['boundary_case_inventory_complete'])
        self.assertFalse(data['whole_bank_complete'])
        self.assertFalse(data['global_state_compatibility_certified'])
        self.assertEqual(len(data['interfaces']),30);self.assertEqual(len(data['interactions']),435)
        self.assertTrue(all(not row['can_discard_other_slots'] and row['normalized_geometric_boundary_count'] is None
                            for row in data['interactions']))
        for row in data['interactions']:
            self.assertEqual(sum(map(int,row['logical_input_patterns'].values())),int(data['legal_game_inputs']))
        duplicate=boundary_inventory(self.req,self.manifest,self.states*2,self.proof)
        self.assertEqual(duplicate['legal_game_inputs'],data['legal_game_inputs'])
        self.assertEqual(duplicate['prepared_module_domain']['logical_family_mask_inputs'],
                         data['prepared_module_domain']['logical_family_mask_inputs'])
        self.assertEqual(duplicate['prepared_module_domain']['prepared_choices'],
                         2*data['prepared_module_domain']['prepared_choices'])

    def test_fixed_proofs_cannot_be_used_for_unresolved_exteriors(self):
        for source in self.boundary_sources:
            a=describe(source,'fixed_exterior');b=describe(source,'unresolved_exterior')
            self.assertNotEqual(a['key'],b['key'])
            with self.assertRaises(ValueError):require_same_kind(a,b)
            self.assertFalse(b['certifies_exterior_completion'])
            self.assertTrue(b['requires_complete_union_validation'])

    def test_unknown_ink_is_a_variable_but_cut_heading_remains_a_boundary(self):
        checked=0
        for source in self.boundary_sources:
            contract=obligations(source['drawing'],source['chain'])
            if not contract['pending_edges']:continue
            altered=copy.deepcopy(source);edge=contract['pending_edges'][0]
            flat=altered['drawing']['traces'][edge];x,y=flat[:2]
            altered['drawing']['traces'][edge]=[x,y,x+3,y,x+3,y+3,x,y+3,x,y]+flat[2:]
            self.assertEqual(describe(source,'unresolved_exterior')['key'],
                             describe(altered,'unresolved_exterior')['key'])
            self.assertNotEqual(describe(source,'fixed_exterior')['key'],
                                describe(altered,'fixed_exterior')['key'])
            socket=contract['chains'][0]['socket'];changed=copy.deepcopy(source);view=changed['drawing']
            cut_edge=next(i for i,ends in enumerate(view['trace_ends']) if socket in ends)
            flat=view['traces'][cut_edge]
            if view['trace_ends'][cut_edge][0]==socket:
                from board_connector_boundary_state import reverse
                flat=reverse(flat)
            gate=view['ports'][socket]
            flat[-4:-2]=[gate[0]+9,gate[1]] if flat[-4]==gate[0] else [gate[0],gate[1]+9]
            if view['trace_ends'][cut_edge][0]==socket:flat=reverse(flat)
            view['traces'][cut_edge]=flat
            self.assertNotEqual(describe(source,'unresolved_exterior')['key'],describe(changed,'unresolved_exterior')['key'])
            checked+=1
        self.assertGreater(checked,0)

    def test_boundary_keys_preserve_frame_rules_city_geometry_and_half_turn(self):
        for source in self.boundary_sources:
            before=copy.deepcopy(source)
            for mode in ('fixed_exterior','unresolved_exterior'):
                value=describe(source,mode);self.assertEqual(source,before)
                turned=copy.deepcopy(source);view=turned['drawing'];original=source['drawing']
                view['frame_bounds']=rect(original['frame_bounds'],original,True)
                for node,site in view['sites'].items():site['rect']=rect(original['sites'][node]['rect'],original,True)
                view['rings']={node:point(p,original,True) for node,p in original['rings'].items()}
                view['ports']={node:point(p,original,True) for node,p in original['ports'].items()}
                view['traces']=[flat_path(p,original,True) for p in original['traces']]
                for node,p in view['rings'].items():view['slots'][node].update(x=p[0],y=p[1])
                self.assertEqual(value['key'],describe(turned,mode)['key'])
                changed=copy.deepcopy(source);changed['drawing']['ring_trace_gap']+=1
                self.assertNotEqual(value['key'],describe(changed,mode)['key'])
                changed=copy.deepcopy(source);node=next(iter(changed['drawing']['sites']))
                changed['drawing']['sites'][node]['rect'][0]+=1
                self.assertNotEqual(value['key'],describe(changed,mode)['key'])

    def test_inconsistent_graph_or_ring_slot_is_not_a_boundary_state(self):
        source=self.boundary_sources[0]
        changed=copy.deepcopy(source);changed['drawing']['trace_ends'][0][0]='invented-node'
        with self.assertRaises(ValueError):describe(changed,'unresolved_exterior')
        changed=copy.deepcopy(source);node=next(iter(changed['drawing']['rings']))
        changed['drawing']['slots'][node]['x']+=1
        with self.assertRaises(ValueError):describe(changed,'unresolved_exterior')
        changed=copy.deepcopy(source);changed['drawing']['short_diagonal_ring_nodes']=[node]
        with self.assertRaises(ValueError):describe(changed,'unresolved_exterior')

    def test_bulk_generation_rejects_an_unclosed_geometric_inventory(self):
        from board_connector_sector_manifest import require_boundary_inventory
        with self.assertRaisesRegex(AssertionError,'geometric boundary signatures'):
            require_boundary_inventory()


if __name__=='__main__':
    kernel=ctypes.WinDLL('kernel32');kernel.GetCurrentProcess.restype=ctypes.c_void_p
    kernel.SetPriorityClass.argtypes=[ctypes.c_void_p,ctypes.c_ulong]
    kernel.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
    assert kernel.SetPriorityClass(kernel.GetCurrentProcess(),16384)
    assert kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(),0x8000)
    unittest.main()
