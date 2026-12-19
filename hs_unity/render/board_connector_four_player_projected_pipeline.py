"""Four-player revalidation in the expanded, separately versioned universe."""
import ast
import inspect
import board_connector_four_player_pipeline as original
from board_connector_projected_workspace import OUT

namespace=dict(original.main.__globals__,OUT=OUT,__file__=__file__)
changes={'board_connector_sector_resumable_compile.py':'board_connector_sector_equivalent_compile.py',
         'four_player_pipeline.lock':'four_player_projected_pipeline.lock',
         'four_player_progress.json':'four_player_projected_progress.json',
         'four_player_pipeline.log':'four_player_projected_pipeline.log'}
seen=dict.fromkeys(changes,0)
schedule={'sort':0,'package':0}
class Version(ast.NodeTransformer):
    def visit_Assign(self,node):
        self.generic_visit(node)
        if len(node.targets)==1 and isinstance(node.targets[0],ast.Name) and node.targets[0].id=='bindings':
            schedule['sort']+=1
            return [node,*ast.parse("bindings.sort(key=lambda binding:binding['jobs'])").body]
        return node
    def visit_Expr(self,node):
        self.generic_visit(node)
        if ast.unparse(node)=="progress['completed_fixed_interfaces'].append(ordinal)":
            schedule['package']+=1
            return [*ast.parse("if proof['minimum_certified_contexts']==proof['required_contexts']:\n run('board_connector_projected_package.py',['--ordinal',str(ordinal)],'complete_equal_layer_and_native_package')").body,node]
        return node
    def visit_Constant(self,node):
        if isinstance(node.value,str) and node.value in changes:
            seen[node.value]+=1
            return ast.copy_location(ast.Constant(changes[node.value]),node)
        return node
tree=ast.fix_missing_locations(Version().visit(ast.parse(inspect.getsource(original.main))))
assert all(v==1 for v in seen.values()),seen
assert schedule=={'sort':1,'package':1},schedule
exec(compile(tree,original.main.__code__.co_filename,'exec'),namespace)
if __name__=='__main__':
    from board_connector_sector_manifest import require_boundary_inventory
    require_boundary_inventory()
    namespace['main']()
