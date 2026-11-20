# Authored qualification cases. Values/forcings match the maintained77-checkpoint reference.
const MATRIX_CASES = (
    branch46_1_all=(label="branch46-1-all",profile=:branch46,nplants=1,steps=16,outputs=:all,increment=0.5,seed=1),
    branch46_1_none=(label="branch46-1-none",profile=:branch46,nplants=1,steps=16,outputs=:none,increment=0.5,seed=1),
    branch46_4_all=(label="branch46-4-all",profile=:branch46,nplants=4,steps=16,outputs=:all,increment=0.5,seed=1),
    branch46_4_none=(label="branch46-4-none",profile=:branch46,nplants=4,steps=16,outputs=:none,increment=0.5,seed=1),
    merisier=(label="merisier",profile=:merisier,nplants=1,steps=8,outputs=:all,increment=0.5,seed=1),
)
const CASE = (nplants=1,steps=16,outputs=:all,increment=0.5,seed=1)
