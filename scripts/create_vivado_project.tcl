# ==============================================================================
# Vivado Project Creation Script - SmartHouse Controller (Zybo Z7-10)
# Usage (from repository root in Vivado Tcl Console or batch mode):
#   vivado -mode batch -source scripts/create_vivado_project.tcl
# ==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file normalize [file join $script_dir ..]]
set proj_name  "smarthouse_controller"
set proj_dir   [file join $repo_root "vivado_project"]
set part_name  "xc7z010clg400-1"

create_project $proj_name $proj_dir -part $part_name -force
set_property target_language VHDL [current_project]

# Add RTL design sources
add_files -fileset sources_1 [list \
    [file join $repo_root "src" "smarthouse_controller.vhd"] \
]
set_property top SmartHouse_Controller [get_filesets sources_1]

# Add Zybo Z7-10 constraints
add_files -fileset constrs_1 [list \
    [file join $repo_root "constraints" "zybo_z7_10.xdc"] \
]

# Add simulation testbenches
add_files -fileset sim_1 [list \
    [file join $repo_root "sim" "tb_smarthouse_assertions.vhd"] \
    [file join $repo_root "sim" "tb_smarthouse_waveform.vhd"] \
]
set_property top Course_simulation [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

puts "INFO: Vivado project created at $proj_dir"
