"""Finite logical requirements for optimized connector interaction tables.

This inventory is not an optimization certificate. Pair replay and sampled
whole boards are recorded separately and cannot close sector coverage.
"""
from board_connector_requirements import OUT,BASE,ROOT,read,digest
from board_connector_tensor_validation import write
from itertools import combinations
from collections import Counter, defaultdict
from functools import lru_cache
import json


@lru_cache(maxsize=2048)
def distinct_choices(matrix):
    """Weighted injection count, without expanding rotations or boards."""
    if not matrix:return 1
    rows={0:1}
    for weights in matrix:
        following=defaultdict(int)
        for used,total in rows.items():
            for i,weight in enumerate(weights):
                if weight and not used & (1<<i):following[used | (1<<i)]+=total*weight
        rows=following
    return sum(rows.values())


class BoundaryInputs:
    """Exact GAME inputs. Prepared bodies/paths/marker pixels are choices.

    This contract deliberately makes no geometric independence claim.
    A seam's active bit is derived from BOTH printed reciprocal ports.
    Counting classes here are arithmetic reuse, never route equivalence.
    """
    def __init__(self,requirements,players=4,states=None):
        assert players==4
        self.req=requirements;self.layout=requirements['layouts'][str(players)]
        self.slots=tuple(sorted(self.layout['variables']))
        self.groups=tuple(tuple(group) for group in self.layout['all_different'].values())
        grouped=[slot for group in self.groups for slot in group]
        assert len(grouped)==len(set(grouped)) and set(grouped)<=set(self.slots)
        self.ungrouped=tuple(slot for slot in self.slots if slot not in grouped)
        self.count_cache={};self.count_classes={}
        self.module_registry=None if states is None else frozenset(
            self.module_key(state) for state in states if int(state['players'])==players)

    @staticmethod
    def module_key(state):
        return (int(state['players']),state['slot'],state['family'],state['tile'],int(state['rotation']),
                int(state['mask']),state['variant'],state['packet_sha256'],tuple(sorted(state['exits'].items())))

    def required_ports(self,wires):
        from board_connector_requirements import DIRS,OPPOSITE
        masks={slot:0 for slot in self.slots}
        for wire in wires:
            direction=wire['direction']
            masks[wire['a']] |= 1<<DIRS.index(direction)
            masks[wire['b']] |= 1<<DIRS.index(OPPOSITE[direction])
        return masks

    def factors(self,masks):
        factors=[]
        def weights(slot):
            result=Counter()
            for value in self.layout['variables'][slot]['values']:
                variant=self.req['variants'][value]
                if variant['port_bits'] & masks.get(slot,0)==masks.get(slot,0):result[variant['tile']]+=1
            return result
        for group in self.groups:
            columns=tuple(sorted({self.req['variants'][value]['tile']
                                  for slot in group for value in self.layout['variables'][slot]['values']}))
            matrix=tuple(sorted(tuple(weights(slot)[tile] for tile in columns) for slot in group))
            # Column names are kept: two equal counts do not equate geometry.
            factors.append(('distinct',columns,matrix))
        for slot in self.ungrouped:factors.append(('independent',slot,sum(weights(slot).values())))
        return tuple(sorted(factors,key=repr))

    def count(self,wires=()):
        masks=self.required_ports(wires);key=tuple(masks[slot] for slot in self.slots)
        if key not in self.count_cache:
            factors=self.factors(masks);total=1
            for factor in factors:
                total*=distinct_choices(factor[2]) if factor[0]=='distinct' else factor[2]
            from board_connector_requirements import token
            signature=token(factors)
            self.count_classes.setdefault(signature,dict(factors=factors,count=str(total)))
            self.count_cache[key]=(total,signature)
        return self.count_cache[key]

    def patterns(self,wires):
        assert 1<=len(wires)<=2
        total,_=self.count();a,_=self.count(wires[:1])
        if len(wires)==1:return {'0':str(total-a),'1':str(a)}
        b,_=self.count(wires[1:]);both,_=self.count(wires)
        result={'00':str(total-a-b+both),'01':str(b-both),
                '10':str(a-both),'11':str(both)}
        assert all(int(v)>=0 for v in result.values()) and sum(map(int,result.values()))==total
        return result

    def validate_values(self,values):
        if set(values)!=set(self.slots):return False
        if any(value not in self.layout['variables'][slot]['values'] for slot,value in values.items()):return False
        return all(len({self.req['variants'][values[slot]]['tile'] for slot in group})==len(group)
                   for group in self.groups)

    def validate_modules(self,selected):
        """One shared module per slot; all active exits belong to THAT state."""
        from board_connector_selector import Selectors
        if self.module_registry is None:raise ValueError('Module validation requires the registered native state catalogue')
        if set(selected)!=set(self.slots):return False
        try:
            if any(self.module_key(state) not in self.module_registry for state in selected.values()):return False
        except (KeyError,TypeError,ValueError):return False
        values={slot:str(state['tile'])+'/'+str(int(state['rotation'])) for slot,state in selected.items()}
        if not self.validate_values(values):return False
        actual=Selectors(self.req).masks(4,values)
        from board_connector_requirements import DIRS
        for slot,state in selected.items():
            if state['slot']!=slot or int(state['players'])!=4 or int(state['mask'])!=actual[slot]:return False
            if set(state['exits'])!={direction for i,direction in enumerate(DIRS) if actual[slot] & (1<<i)}:return False
        return True


def boundary_inventory(requirements,manifest,states,bindings):
    """One factored catalogue, not files/queue entries per board or pixel."""
    model=BoundaryInputs(requirements);wires=sorted((w for w in manifest['interfaces'] if w['players']==4),key=lambda w:w['id'])
    interactions=sorted((w for w in manifest['interactions'] if w['players']==4),key=lambda w:w['id'])
    assert len(wires)==30 and len(interactions)==435
    by_id={wire['id']:wire for wire in wires};modules=defaultdict(set);logical=set();prepared=Counter()
    for i,state in enumerate(states):
        if int(state['players'])!=4:continue
        slot=state['slot'];assert slot in model.slots
        logical.add((slot,state['tile'],int(state['rotation']),int(state['mask'])))
        modules[slot].add(state['family']);prepared[slot]+=1
    total,_=model.count()
    interface_rows=[];interaction_rows=[]
    for wire in wires:
        _,count_class=model.count((wire,))
        interface_rows.append(dict(id=wire['id'],a=wire['a'],b=wire['b'],direction=wire['direction'],
            through_one=wire['through_one'],intermediate_slots=wire['intermediate_slots'],
            logical_input_patterns=model.patterns((wire,)),active_count_class=count_class))
    for interaction in interactions:
        pair=[by_id[name] for name in interaction['interfaces']]
        _,count_class=model.count(tuple(pair))
        interaction_rows.append(dict(id=interaction['id'],interfaces=interaction['interfaces'],
            shared_slots=sorted({pair[0]['a'],pair[0]['b']} & {pair[1]['a'],pair[1]['b']}),
            logical_input_patterns=model.patterns(tuple(pair)),both_active_count_class=count_class,
            geometry_scope='full_board',can_discard_other_slots=False,
            normalized_geometric_boundary_count=None))
    return dict(schema=1,players=4,complete_logical_input_contract=True,
        boundary_case_inventory_complete=False,geometric_equivalence_complete=False,
        whole_bank_complete=False,global_state_compatibility_certified=False,
        legal_game_inputs=str(total),game_input_key=['slot','tile','rotation'],
        derived_input_fields=['reciprocal_native_port_mask'],
        compiler_choices_not_game_inputs=['prepared_body_variant','road_path','marker_position'],
        exact_integer_encoding='decimal strings; counts exceed IEEE-754 exact integers',
        factored_domain=dict(slots={slot:dict(values=model.layout['variables'][slot]['values'],
            cell=model.layout['variables'][slot]['cell'],boundary=model.layout['variables'][slot]['boundary']) for slot in model.slots},
            all_different=model.layout['all_different'],native_mask_rule=model.layout['native_mask_rule']),
        interfaces=interface_rows,interactions=interaction_rows,count_classes=model.count_classes,
        prepared_module_domain=dict(states=bindings['states'],states_sha256=bindings['states_sha256'],
            selector={'players':4},logical_family_mask_inputs=len(logical),prepared_choices=sum(prepared.values()),
            per_slot={slot:dict(families=len(modules[slot]),prepared_choices=prepared[slot]) for slot in model.slots},
            all_incident_interfaces_share_one_module_state=True),
        boundary_signature_requirements=dict(
            fixed=['frame_and_pixel_contract','city_frames','native_graph_and_retained_degrees',
                   'selected_module_state','known_road_footprint','cut_coordinates_and_entry_directions'],
            shared=['junction_coordinates','entry_side_ownership','same_native_edge_identity'],
            unresolved=['unselected_exterior_road_footprint','unselected_shared_junction_pose'],
            unresolved_fields_must_not_be_replaced_by_old_fixed_strokes=True,
            c8_fifth_entry='One short diagonal only on an actual retained degree-five C8 node.'),
        unresolved_obligations=[
            'Close geometric signatures of the unresolved exterior, not merely endpoint module combinations.',
            'Prove any restriction to local corridors before dropping the other slots: current permitted region is the whole board.',
            'Verify shared junctions and common module assignments jointly; pair counts alone do not prove global compatibility.',
            'Transfer geometric optima only under a proved geometric equivalence; arithmetic count classes cannot be used as route keys.'],
        scope='Complete factored four-player GAME input domain and exact activation counts for all 30 seams and 435 pairs. Counts are not required route counts, geometric boundary classes, or an optimization certificate.')


def build_boundary_inventory():
    requirements=read(OUT/'requirements.json');manifest=read(OUT/'sector_manifest.json')
    assert manifest['requirements_sha256']==digest(OUT/'requirements.json')
    assert all(digest(BASE/name)==stamp for name,stamp in requirements['sources'].items())
    proof=read(OUT/'sector_inputs/c8_rebound/native_state_verification.json')
    path=OUT/proof['states'];assert digest(path)==proof['states_sha256']
    with path.open(encoding='utf-8') as stream:states=[json.loads(line) for line in stream if line.strip()]
    result=boundary_inventory(requirements,manifest,states,proof)
    result['sources']={name:digest(OUT/name) for name in ('requirements.json','sector_manifest.json',
        'sector_inputs/c8_rebound/native_state_verification.json')}
    from pathlib import Path
    result['builder_sha256']=digest(Path(__file__))
    result['geometry_key_contract']={
        'file':'hs_unity/render/board_connector_boundary_state.py',
        'sha256':digest(ROOT/'hs_unity/render/board_connector_boundary_state.py'),
        'obligation_source_sha256':digest(ROOT/'hs_unity/render/board_connector_sector_joint_boundary.py'),
        'modes':['fixed_exterior','unresolved_exterior'],
        'native_identities_retained':True,'half_turn_and_chain_reversal':True,
        'unresolved_stroke_and_marker_pixels_not_key_fields':True,
        'cut_heading_and_coordinate_are_key_fields':True,
        'equal_keys_certify_whole_boards':False}
    checkpoint=read(OUT/'sector_inputs/c8_rebound/current_checkpoint.json')
    native=checkpoint.get('boundary_inventory_correction',{}).get('native_key_verification')
    if native is not None:
        checker=ROOT/'hs_unity/render/board_connector_boundary_state_test.gd'
        if (native.get('python_descriptor_sha256')==result['geometry_key_contract']['sha256']
                and checker.is_file() and native.get('checker_sha256')==digest(checker)):
            from board_connector_sector_context_batch import sources
            assert native['complete'] and native['native_sources']==sources(True)
            assert digest(OUT/native['packet'])==native['packet_sha256']
            assert digest(OUT/native['report'])==native['report_sha256']
            receipt=read(OUT/native['report'])
            assert receipt['checked_descriptors']==native['checked_descriptors']
            assert receipt['repeated_keys_checked']==native['repeated_keys_checked']
            assert receipt['checker_sha256']==native['checker_sha256']
            result['geometry_key_contract']['native_regression']=native
            # The replay contains every existing canonical input of this
            # small interface, not just a seed sample. Retain the reusable
            # grouping and its exact original native-member multiplicities.
            from board_connector_requirements import token
            packet=read(OUT/native['packet'])
            tested={token(case['source']):next(value['key'] for value in case['expected']
                if value['payload']['kind']=='unresolved_exterior') for case in packet['cases']}
            shard_path=OUT/'sector_inputs/c8_rebound/all_active_contexts/inventory_26.json'
            shard=read(shard_path);groups={}
            for context,binding in shard['contexts'].items():
                path=OUT/binding['file'];assert digest(path)==binding['sha256']
                signature=tested[token(read(path))]
                group=groups.setdefault(signature,dict(key=signature,representative=context,members=[]))
                group['members'].append([context,binding['members']])
            assert sum(len(group['members']) for group in groups.values())==shard['unique_contexts']
            total_members=sum(count for group in groups.values() for _,count in group['members'])
            result['closed_conditional_fragment_domains']=[dict(ordinal=26,
                interface=shard['interface'],kind='unresolved_exterior',
                canonical_input_contexts=shard['unique_contexts'],native_input_members=total_members,
                boundary_classes=len(groups),groups=sorted(groups.values(),key=lambda g:g['key']),
                input_inventory=shard_path.relative_to(OUT).as_posix(),input_inventory_sha256=digest(shard_path),
                native_replay_packet_sha256=native['packet_sha256'],
                conditional_input_coverage_complete=True,route_optimality_certified=False,
                exterior_completion_certified=False,whole_board_compatibility_certified=False)]
            # A bounded native replay is evidence about the descriptor.
            # It cannot close all joint geometric input domains.
            assert not result['boundary_case_inventory_complete']
    target=OUT/'sector_inputs/boundary_inventory_4.json';pending=target.with_suffix('.pending')
    write(pending,result);pending.replace(target)
    return result


def require_boundary_inventory():
    data=read(OUT/'sector_inputs/boundary_inventory_4.json')
    assert data.get('complete_logical_input_contract'), 'Logical boundary inputs are not closed'
    assert data.get('boundary_case_inventory_complete') and data.get('geometric_equivalence_complete'), \
        'Mass compilation is disabled: geometric boundary signatures and their complete coverage are not yet certified'
    assert all(digest(OUT/name)==stamp for name,stamp in data['sources'].items())
    assert data['geometry_key_contract']['sha256']==digest(ROOT/data['geometry_key_contract']['file'])
    assert len(data['interfaces'])==30 and len(data['interactions'])==435
    assert all(isinstance(row.get('normalized_geometric_boundary_count'),int)
               and row['normalized_geometric_boundary_count']>=0 for row in data['interactions'])
    return data


def build():
    requirements=read(OUT/'requirements.json')
    assert all(digest(BASE/name)==stamp for name,stamp in requirements['sources'].items())
    interfaces=[];interactions=[]
    for players,layout in requirements['layouts'].items():
        for key,wire in sorted(layout['seams'].items()):
            interfaces.append({'id':players+'/'+key,'players':int(players),**wire})
        legacy={tuple(sorted(pair)) for pair in layout['simultaneous_interactions']}
        for left,right in combinations(sorted(layout['seams']),2):
            a,b=layout['seams'][left],layout['seams'][right]
            hint=sorted(set(a['input_slots'])|set(b['input_slots']))
            slots=sorted(layout['variables'])
            lo=[min(a['region'][axis],b['region'][axis]) for axis in (0,1)]
            hi=[max(a['region'][axis]+a['region'][axis+2],b['region'][axis]+b['region'][axis+2]) for axis in (0,1)]
            interactions.append({'id':players+'/'+left+'/'+right,'players':int(players),
                'interfaces':[players+'/'+left,players+'/'+right],
                'original_corridor_hull':[lo[0],lo[1],hi[0]-lo[0],hi[1]-lo[1]],
                'permitted_geometry_region':[4,4,633,306],
                'legacy_local_overlap':(left,right) in legacy,
                'local_input_scope_hint':hint,
                'input_slots':slots,'tile_domains':{slot:layout['variables'][slot]['values'] for slot in slots},
                'all_different':{group:[slot for slot in members if slot in slots]
                                 for group,members in layout['all_different'].items()},
                'required_certificate':'all legal boundary signatures, compatible native states and conditional minimum bends/length',
                'normalized_boundary_case_count':None})
    assert len(interfaces)==64 and len(interactions)==708
    assert sum(row['legacy_local_overlap'] for row in interactions)==540
    assert len({row['id'] for row in interfaces})==64 and len({row['id'] for row in interactions})==708
    result={'schema':1,'requirements_sha256':digest(OUT/'requirements.json'),
        'tile_rotations':len(requirements['variants']),'local_families':len(read(OUT/'prefab_bodies.json')['families']),
        'interface_types':len(interfaces),'through_one_interface_types':sum(row['through_one'] for row in interfaces),
        'interaction_types':len(interactions),'interfaces':interfaces,'interactions':interactions,
        'legacy_local_overlap_types':540,'additional_unrestricted_geometry_pairs':168,
        'optimization_order':['visible_bends','visible_length'],
        'inventory_complete':True,'optimized_sector_coverage_complete':False,
        'boundary_case_inventory_complete':False,'global_state_compatibility_certified':False,
        'scope':'All interface pairs, without assuming optimized roads stay in their original corridor hulls. Logical input scopes are conservative full layouts; geometric boundary signatures, shared states and multiway junction obligations still require certification.'}
    write(OUT/'sector_manifest.json',result)
    return result


def require_complete(players=None):
    assert players in (None,4), 'The current reduced bank scope is four players only'
    if players==4:require_boundary_inventory()
    # Native provenance is authoritative. A generic geometry whitelist must
    # never turn another tile's degree-five node into an allowed fifth entry.
    from board_connector_c8_policy import is_c8_ring
    for family,masks in read(OUT/'native_fragments.json')['profiles'].items():
        for profile in masks.values():
            for node in profile['rendering']['short_diagonal_ring_nodes']:
                assert family.split('/')[0]=='C8' and is_c8_ring(node)
                assert int(profile['fragment']['degrees'][node])==5
    path=OUT/('sector_bank_verification.json' if players is None else 'sector_bank_4_verification.json')
    assert path.is_file(),('Full optimized-sector coverage and compatibility certificate required; whole-board samples cannot certify bank completion'
                         if players is None else 'Four-player bank requires all 30 interfaces, all 435 interaction types and their independent optimality/compatibility certificate')
    proof=read(path)
    assert proof.get('complete') and proof.get('optimality_complete') and proof.get('global_state_compatibility_certified')
    assert proof['sector_manifest_sha256']==digest(OUT/'sector_manifest.json')
    manifest=read(OUT/'sector_manifest.json')
    interfaces=[row for row in manifest['interfaces'] if players is None or row['players']==players]
    interactions=[row for row in manifest['interactions'] if players is None or row['players']==players]
    if players is not None:
        assert proof.get('players')==players and len(interfaces)==30 and len(interactions)==435
    assert proof['interface_types']==len(interfaces) and proof['interaction_types']==len(interactions)
    assert manifest['requirements_sha256']==digest(OUT/'requirements.json')
    assert all(digest(BASE/name)==stamp for name,stamp in read(OUT/'requirements.json')['sources'].items())
    assert sorted(proof['interface_ids'])==sorted(row['id'] for row in interfaces)
    assert sorted(proof['interaction_ids'])==sorted(row['id'] for row in interactions)
    assert proof['missing_boundary_cases']==proof['uncertified_optima']==proof['compatibility_failures']==0
    # Counts/flags alone are insufficient: a matching independent checker
    # and its complete per-domain proof files must accompany the result.
    verifier=ROOT/'hs_unity/render/board_connector_sector_verify.gd'
    assert verifier.is_file() and proof['verifier_sha256']==digest(verifier)
    assert proof.get('domain_proofs')
    for relative,stamp in proof['domain_proofs'].items():assert digest(OUT/relative)==stamp
    return proof


if __name__=='__main__':
    import sys
    if sys.argv[1:]==['--boundary-inputs']:
        import ctypes
        kernel=ctypes.WinDLL('kernel32');kernel.GetCurrentProcess.restype=ctypes.c_void_p
        kernel.SetPriorityClass.argtypes=[ctypes.c_void_p,ctypes.c_ulong]
        kernel.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
        assert kernel.SetPriorityClass(kernel.GetCurrentProcess(),16384)
        assert kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(),0x8000)
        result=build_boundary_inventory()
    else:
        assert not sys.argv[1:]
        result=build()
    print({k:v for k,v in result.items() if not isinstance(v,(dict,list))})
