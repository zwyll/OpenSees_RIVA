# Public selector/copy/trial-state contracts. Requires column_probe.cpp.
load [lindex $argv 0]
set output [lindex $argv 1]
file mkdir $output
set row {0.64 483.48301127222084 1.25 1.125 122.44207260468994 0.945 0.025 0.78 0.51 10 1.5 0.65}

proc specimen {name options expected {initialXZ 0}} {
    global row
    wipe
    model BasicBuilder -ndm 3 -ndf 4
    nDMaterial $name 1 {*}$row -stage 1 -initialStress -100 -100 -100 0 0 $initialXZ -nSub 16 -BiasVolume 1 {*}$options
    foreach {n x y z} {1 0 0 0 2 1 0 0 3 1 1 0 4 0 1 0 5 0 0 1 6 1 0 1 7 1 1 1 8 0 1 1} {
        node $n $x $y $z
    }
    element SSPbrickUP 1 1 2 3 4 5 6 7 8 1 550000 1 1e-5 1e-5 1e-5 0.6 2.381e-6 0 0 0
    if {[columnProbe materialIdentity 1] ne $name || [eleResponse 1 reversalType] != $expected} {
        error "Material copy lost identity or reversal type"
    }
    columnProbe update
    columnProbe commit
}

proc setDisplacements {gx gy ez} {
    foreach n {5 6 7 8} {
        setNodeDisp $n 1 $gx -commit
        setNodeDisp $n 2 $gy -commit
        setNodeDisp $n 3 $ez -commit
    }
}
proc trial {gx gy ez} {
    setDisplacements $gx $gy $ez
    columnProbe update
    return [concat [eleResponse 1 stress] [eleResponse 1 state]]
}

proc history {name options expected speculative {path rotating}} {
    specimen $name $options $expected [expr {$path eq "biased" ? 5. : 0.}]
    set result {}
    set previous {0 0 0}
    for {set i 1} {$i<=256} {incr i} {
        set t [expr {double($i)/128}]
        set gx [expr {.003*sin(2*acos(-1)*$t)}]
        set gy [expr {.0015*(1-cos(2*acos(-1)*$t))}]
        set ez [expr {.0001*$t}]
        if {$path eq "cyclic"} {set gy 0; set ez 0}
        set committed [concat [eleResponse 1 stress] [eleResponse 1 state]]
        set reversals [eleResponse 1 reversals]
        if {$speculative} {
            trial [expr {$gx+.002}] [expr {$gy-.001}] [expr {$ez-.0002}]
            # setNodeDisp -commit preserves earlier nodal components but also
            # changes nodal history. Restore it before Domain::revert updates
            # the element again from the reverted material state.
            setDisplacements {*}$previous
            columnProbe revert
            if {[concat [eleResponse 1 stress] [eleResponse 1 state]] ne $committed} {
                error "Type $expected revert did not restore committed state"
            }
            # Also check replacement of an unreverted Newton trial.
            trial [expr {$gx-.002}] [expr {$gy+.001}] [expr {$ez+.0002}]
        }
        set accepted [trial $gx $gy $ez]
        if {$expected == 3 && $speculative} {
            # Repeat the solid strain, then replace it and return to it.
            # Both the stress/state and the tangent must follow the trial.
            set tangent [columnProbe matrix 1 tangent]
            foreach replace {0 1} {
                if {$replace} {
                    if {[trial [expr {$gx+1.e-10}] $gy $ez] eq $accepted} {
                        error "A changed type-3 strain reused an earlier response"
                    }
                }
                if {[trial $gx $gy $ez] ne $accepted ||
                    [columnProbe matrix 1 tangent] ne $tangent} {
                    error "Repeated type-3 trial changed stress, state or tangent"
                }
            }
        }
        lappend result $accepted
        set events [expr {[eleResponse 1 reversals]-$reversals}]
        if {$events<0 || $events>1} {error "More than one reversal in a host increment"}
        columnProbe commit
        set previous [list $gx $gy $ez]
    }
    return $result
}

# Reject invalid, missing, duplicate-conflicting and incompatible selections.
foreach {name options} {
    RIVASAND02 {-reversalType 1 -researchVariant consistent}
    RIVASAND02 {-researchVariant none -researchVariant bounded}
    RIVASAND02 {-researchVariant consistent -researchVariant none}
    RIVASAND02 {-reversalLatch}
    RIVASAND02 {-reversalType 2 -researchVariant bounded}
    RIVASAND02 {-reversalType 2 -researchVariant transition}
    RIVASAND02 {-researchVariant transition -researchVariant bounded}
    RIVASAND02 {-researchVariant transition -reversalLatch}
    RIVASAND02BranchReversalResearch {-researchVariant bounded}
    RIVASAND02 {-reversalType 3 -researchVariant}
    RIVASAND02 {-reversalType 3 -researchVariant unknown}
    RIVASAND02 {-reversalType 3 -researchVariant bounded -researchVariant consistent}
    RIVASAND02 {-reversalType 3 -researchVariant consistent -reversalLatch}
    RIVASAND02 {-reversalType 1 -TanType 2}
    RIVASAND02 {-reversalType 2 -TanType 3}
    RIVASAND02 {-researchVariant none -TanType 3}
    RIVASAND02 {-TanType 2 -researchVariant none}
    RIVASAND02 {-TanType 3 -TanType 0}
    RIVASAND02 {-reversalType 3 -researchVariant bounded -TanType 4}
    RIVASAND02 {-reversalType 0}
    RIVASAND02 {-reversalType 4}
    RIVASAND02 {-reversalType -1}
    RIVASAND02 {-reversalType 1.5}
    RIVASAND02 {-reversalType bad}
    RIVASAND02 {-reversalType}
    RIVASAND02 {-reversalType 1 -reversalType 2}
    RIVASAND02 {-reversalType 3 -reversalType 1}
    RIVASAND02 {-reversalType 2 -reversalLatch}
    RIVASAND02 {-reversalLatch -reversalType 2}
    RIVASAND02 {-reversalType 3 -reversalLatch}
    RIVASAND02 {-reversalLatch -reversalType 3}
    RIVASAND02BranchReversalResearch {-reversalType 1}
    RIVASAND02BranchReversalResearch {-reversalType 3}
    RIVASAND02 {-reversalType 1 -reversalGuard 0.0001}
    RIVASAND02 {-reversalType 2 -reversalGuard 0.0001}
    RIVASAND02BranchReversalResearch {-reversalGuard 0.0001}
    RIVASAND02 {-reversalType 3 -reversalGuard -1}
    RIVASAND02 {-reversalType 3 -reversalGuard Inf}
    RIVASAND02 {-reversalType 3 -reversalGuard NaN}
    RIVASAND02 {-reversalType 3 -reversalGuard bad}
    RIVASAND02 {-reversalType 3 -reversalGuard}
    RIVASAND02 {-reversalType 3 -reversalGuard 0 -reversalGuard 0.0001}
    RIVASAND02 {-reversalType 3 -reversalGuard 0.0001 -reversalLatch}
} {
    wipe
    model BasicBuilder -ndm 3 -ndf 4
    if {![catch {nDMaterial $name 1 {*}$row {*}$options}]} {
        error "Accepted unsupported options: $name $options"
    }
}

# Inspect element copies after creation and reset, including partial overrides.
foreach {options mode variant guard tangent} {
    {}                                      3 2 0.0001 3
    {-reversalType 3}                       3 2 0.0001 3
    {-researchVariant bounded}              3 2 0.0001 3
    {-researchVariant transition}           3 3 0.0001 3
    {-researchVariant consistent}           3 1 0.0001 3
    {-reversalGuard 0}                      3 2 0      3
    {-TanType 0}                            3 2 0.0001 0
    {-TanType 1 -reversalGuard 0.002}       3 2 0.002  1
    {-TanType 2}                            3 2 0.0001 2
    {-researchVariant none}                 3 0 0.0001 0
    {-reversalType 1}                       1 0 0      0
    {-reversalType 2}                       2 0 0      0
    {-TanType 1 -reversalType 2}            2 0 0      1
} {
    specimen RIVASAND02 $options $mode
    foreach restart {0 1} {
        if {$restart} {reset}
        foreach {name value} [list reversalType $mode researchVariant $variant reversalGuard $guard TanType $tangent] {
            if {[eleResponse 1 $name] != $value} {error "$options lost $name=$value"}
        }
    }
}
set defaults {-researchVariant bounded -reversalType 3 -reversalGuard 0.0001 -TanType 3}
foreach path {rotating cyclic} {
    set reference [history RIVASAND02 $defaults 3 0 $path]
    set referenceStiffness [columnProbe matrix 1 tangent]
    set flow [list [eleResponse 1 flowPath] [eleResponse 1 flowActivation]]
    if {[history RIVASAND02 {} 3 1 $path] ne $reference ||
        [columnProbe matrix 1 tangent] ne $referenceStiffness ||
        [list [eleResponse 1 flowPath] [eleResponse 1 flowActivation]] ne $flow} {
        error "Default material changed on $path relative to explicit bounded options"
    }
}
# Compare the three original reversal laws without bounded history or a guard.
foreach mode {1 2 3} {
    set options [list -reversalType $mode -reversalType $mode -researchVariant none -reversalGuard 0]
    set baseline($mode) [history RIVASAND02 $options $mode 0]
    foreach tangent {0 1} {
        if {[history RIVASAND02 [concat $options [list -TanType $tangent]] $mode 1] ne $baseline($mode)} {
            error "Type $mode stress/state depends on speculative trials or tangent choice"
        }
    }
    if {$mode!=1} {
        database File "$output/unsupported_checkpoint_$mode"
        if {![catch {save 1}]} {error "Research type $mode checkpoint unexpectedly succeeded"}
    }
}
if {[history RIVASAND02 {-reversalType 1} 1 0] ne $baseline(1)} {error "Explicit type 1 changed"}
if {[history RIVASAND02BranchReversalResearch {} 2 0] ne $baseline(2)} {error "Default alias type 2 changed"}
if {[history RIVASAND02BranchReversalResearch {-reversalType 2} 2 0] ne $baseline(2)} {
    error "Explicit alias type 2 differs"
}
if {$baseline(1) eq $baseline(2) || $baseline(2) eq $baseline(3) || $baseline(1) eq $baseline(3)} {
    error "Rotating path did not distinguish the three rules"
}

foreach mode {1 2 3} {
    if {[history RIVASAND02 [list -reversalType $mode -reversalGuard 0 -researchVariant none] $mode 0] ne $baseline($mode)} {
        error "Explicit zero guard changed type $mode"
    }
}
set literalCyclic [history RIVASAND02 {-reversalType 3 -researchVariant none -reversalGuard 0} 3 0 cyclic]
foreach guard {0.0001 1.0} {
    set options [list -reversalGuard $guard -reversalType 3 -reversalGuard $guard -researchVariant none]
    set guarded [history RIVASAND02 $options 3 0 cyclic]
    if {[eleResponse 1 reversalGuard] != $guard} {error "Copy lost guard setting"}
    foreach tangent {0 1} {
        if {[history RIVASAND02 [concat $options [list -TanType $tangent]] 3 1 cyclic] ne $guarded} {
            error "Guarded path depends on speculative trials or tangent choice"
        }
    }
    database File "$output/unsupported_guard_checkpoint_$guard"
    if {![catch {save 1}]} {error "Guarded type 3 checkpoint unexpectedly succeeded"}
}
if {$guarded eq $literalCyclic} {error "Large synthetic guard did not affect events"}

# Distinct guard settings must coexist within one Domain (no global switch).
specimen RIVASAND02 {} 3
nDMaterial RIVASAND02 2 {*}$row -stage 1 -initialStress -100 -100 -100 0 0 0 -nSub 16 -BiasVolume 1 -reversalType 3 -reversalGuard 0
element SSPbrickUP 2 1 2 3 4 5 6 7 8 2 550000 1 1e-5 1e-5 1e-5 0.6 2.381e-6 0 0 0
columnProbe update
columnProbe commit
for {set i 1} {$i<=128} {incr i} {
    trial [expr {1e-10*sin(2*acos(-1)*$i/32)}] 0 0
    columnProbe commit
}
if {[eleResponse 1 reversalGuard]!=0.0001 || [eleResponse 2 reversalGuard]!=0 ||
    [eleResponse 1 reversals]!=0 || [eleResponse 2 reversals]<=0} {
    error "Guard failed to suppress tiny cycles independently per material"
}
reset
if {[eleResponse 1 reversalGuard]!=0.0001 || [eleResponse 2 reversalGuard]!=0} {
    error "Revert-to-start lost guard configuration"
}
specimen RIVASAND02 {-reversalType 1 -reversalLatch} 1
if {[eleResponse 1 reversalLatch]!=1} {error "Type 1 lost latch support"}
if {[eleResponse 1 researchVariant]!=0} {error "Unexpected default research variant"}

# Prescribe identical strains with and without rejected iterations. The bounded
# flow history is separate from the legacy state vector, so check it explicitly.
set flags {-reversalType 3 -reversalGuard 0.0001}
set original [history RIVASAND02 [concat $flags {-researchVariant none}] 3 0 cyclic]
if {[eleResponse 1 researchVariant]!=0} {error "Explicit none selected a research variant"}
foreach {variant code} {consistent 1 bounded 2 transition 3} {
    set options [concat $flags [list -researchVariant $variant]]
    set response($variant) [history RIVASAND02 $options 3 0 cyclic]
    if {$response($variant) eq $original} {error "$variant did not change the cyclic response"}
    if {$variant in {bounded transition}} {
        set flow [list [eleResponse 1 flowPath] [eleResponse 1 flowActivation]]
        lassign $flow path activation
        if {!($path>0 && $activation>0 && $activation<1)} {error "Invalid cyclic flow $flow"}
    }
    foreach tangent {0 1 2 3} {
        set args [concat [list -TanType $tangent -researchVariant $variant] $options]
        if {[history RIVASAND02 $args 3 1 cyclic] ne $response($variant)} {
            error "$variant stress or history changed with tangent or speculative trials"
        }
        if {[eleResponse 1 researchVariant]!=$code || [eleResponse 1 TanType]!=$tangent} {
            error "Material copy lost research variant or tangent selection"
        }
        if {$variant in {bounded transition} &&
            [list [eleResponse 1 flowPath] [eleResponse 1 flowActivation]] ne $flow} {
            error "Speculative trials changed cyclic flow"
        }
    }
    reset
    if {[eleResponse 1 researchVariant]!=$code} {error "Reset lost research variant"}
    if {$variant in {bounded transition} && ([eleResponse 1 flowPath]!=0 || [eleResponse 1 flowActivation]!=0)} {
        error "Reset retained cyclic flow"
    }
}
if {$response(transition) eq $response(bounded)} {error "Cyclic response ignored transition"}
if {$response(consistent) eq $response(bounded)} {error "Cyclic path did not distinguish variants"}
# Check repeated evaluations where the directional tangent actually differs
# from the elastic tangent. The isotropic specimen above has zero static bias.
set savedRow $row
lset row 0 0.45
foreach variant {consistent bounded transition} {
    set options [list -reversalType 3 -reversalGuard 0.0001 -researchVariant $variant]
    foreach tangent {0 3} {
        specimen RIVASAND02 [concat $options [list -TanType $tangent]] 3 12
        set response($tangent) {}
        set stiffness($tangent) {}
        foreach gx {0.0001 0.0003 0.0006 0.0003 0.0001 -0.0002 -0.0004 -0.0001 0.0002} {
            set accepted [trial $gx 0 0]
            set k [columnProbe matrix 1 tangent]
            lappend response($tangent) $accepted
            lappend stiffness($tangent) $k
            if {[trial $gx 0 0] ne $accepted || [columnProbe matrix 1 tangent] ne $k} {
                error "$variant repeated biased trial changed the response"
            }
            columnProbe commit
            # At identical total strain the increment is now zero. An earlier
            # nonzero trial is no longer a valid source for the tangent.
            set zero [trial $gx 0 0]
            set kz [columnProbe matrix 1 tangent]
            columnProbe revert
            if {[trial $gx 0 0] ne $zero || [columnProbe matrix 1 tangent] ne $kz} {
                error "$variant committed trial retained a stale tangent"
            }
        }
    }
    if {$response(0) ne $response(3) || $stiffness(0) eq $stiffness(3)} {
        error "$variant biased path must change tangent only"
    }
}

# A biased specimen exercises the additional history during unloading.
set row $savedRow
lset row 0 0.663
set args {-researchVariant transition -reversalType 3 -TanType 3}
set base [history RIVASAND02 $args 3 0 biased]
if {[history RIVASAND02 $args 3 1 biased] ne $base} {
    error "Transition history changed after a rejected biased trial"
}
set row $savedRow
database File "$output/unsupported_transition_checkpoint"
if {![catch {save 1}]} {error "Transition checkpoint unexpectedly succeeded"}
puts "REVERSAL_TYPES_COMPLETE: variants, parser, copies, defaults, alias, rollback, trial independence, eligibility guard, research restrictions"
wipe
