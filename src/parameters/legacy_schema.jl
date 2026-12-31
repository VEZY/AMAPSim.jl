# A vertical straightening target must stay at π/2. Rounding this factor
# can flip the insertion plane on every other internode.
const LEGACY_DEGREE_TO_RADIAN = deg2rad(1.0)
const LEGACY_BASE_PARAMETER_COUNT = 127
const LEGACY_LATERAL_PARAMETER_COUNT = 120
const LEGACY_LATERAL_GLOBAL_COUNT = 10
const LEGACY_ZONE_PARAMETER_COUNT = 55
const LEGACY_ZONE_COUNT = 2

struct LegacyParameterSpec
    index::Int
    legacy_name::Symbol
    name::Symbol
    kind::Symbol
    group::Symbol
    conversion::Float64
    unit::Symbol
    domain::Symbol
end

function _legacy_spec(
    index,
    legacy_name,
    name,
    kind,
    group;
    conversion=1.0,
    unit=:unresolved,
    domain=:finite,
)
    return LegacyParameterSpec(
        index,
        legacy_name,
        name,
        kind,
        group,
        Float64(conversion),
        unit,
        domain,
    )
end

const LEGACY_SCALAR_SPECS = [
    _legacy_spec(4, :glmaxcalc, :maximum_age, :scalar, :initialization; unit=:count, domain=:integer_nonnegative),
    _legacy_spec(5, :glPhyAgeune, :initial_physiological_age, :scalar, :initialization; unit=:physiological_age, domain=:integer_nonnegative),
    _legacy_spec(6, :glangins, :initial_insertion_angle, :scalar, :initialization; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(7, :gllnginit, :initial_truncated_internode_length, :scalar, :initialization; unit=:legacy_length, domain=:nonnegative),
    _legacy_spec(8, :gllnghoup, :lateral_production_count, :scalar, :initialization; unit=:count, domain=:integer_nonnegative),
    _legacy_spec(9, :glsurfhoup, :initial_truncated_internode_diameter, :scalar, :initialization; unit=:legacy_length, domain=:nonnegative),
]

const LEGACY_AXIS_SPECS = [
    _legacy_spec(11, :rtmaxbrazero, :maximum_branching_order_nature_zero, :curve, :topology; unit=:count, domain=:nonnegative),
    _legacy_spec(12, :rtmaxreiteration, :maximum_reiteration_order, :curve, :topology; unit=:count, domain=:nonnegative),
    _legacy_spec(13, :rtmaxanticipe, :maximum_immediate_branching_order, :curve, :topology; unit=:count, domain=:nonnegative),
    _legacy_spec(14, :rtnumsymb, :symbol_number, :curve, :topology; unit=:identifier),
    _legacy_spec(15, :rtagelim, :maximum_growth_unit_count, :curve, :topology; unit=:count, domain=:nonnegative),
    _legacy_spec(119, :rtmaxetap, :maximum_axis_physiological_age, :curve, :topology; unit=:physiological_age, domain=:nonnegative),
    _legacy_spec(120, :rtlagend, :pruning_lag_after_axis_end, :curve, :topology; unit=:development_time, domain=:nonnegative),
    _legacy_spec(121, :rtlagdeath, :pruning_lag_after_axis_death, :curve, :topology; unit=:development_time, domain=:nonnegative),
    _legacy_spec(122, :rtpbvie, :survival_probability, :surface, :topology; unit=:probability, domain=:probability),
    _legacy_spec(96, :rtpruningcoef, :progressive_pruning_coefficient, :curve, :topology; unit=:ratio, domain=:nonnegative),
    _legacy_spec(19, :rtprogress, :reference_axis_progression_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(123, :rtrythme, :local_growth_rhythm, :curve, :growth; unit=:development_time, domain=:nonnegative),
    _legacy_spec(124, :rtvitesse, :physiological_age_increment, :curve, :growth; unit=:physiological_age),
    _legacy_spec(97, :nbremain, :nondifferentiation_trial_count, :curve, :differentiation; unit=:count),
    _legacy_spec(98, :pbremain, :nondifferentiation_probability, :curve, :differentiation; unit=:probability, domain=:probability),
    _legacy_spec(110, :shiftremain, :nondifferentiation_shift, :curve, :differentiation; unit=:count),
    _legacy_spec(99, :nbtransition, :differentiation_state_count, :curve, :differentiation; unit=:count, domain=:nonnegative),
    _legacy_spec(100, :transitionfrequency1, :differentiation_state_1_frequency, :curve, :differentiation; unit=:weight, domain=:nonnegative),
    _legacy_spec(101, :transitionjump1, :differentiation_state_1_physiological_age, :curve, :differentiation; unit=:physiological_age),
    _legacy_spec(102, :transitionfrequency2, :differentiation_state_2_frequency, :curve, :differentiation; unit=:weight, domain=:nonnegative),
    _legacy_spec(103, :transitionjump2, :differentiation_state_2_physiological_age, :curve, :differentiation; unit=:physiological_age),
    _legacy_spec(104, :transitionfrequency3, :differentiation_state_3_frequency, :curve, :differentiation; unit=:weight, domain=:nonnegative),
    _legacy_spec(105, :transitionjump3, :differentiation_state_3_physiological_age, :curve, :differentiation; unit=:physiological_age),
    _legacy_spec(106, :transitionfrequency4, :differentiation_state_4_frequency, :curve, :differentiation; unit=:weight, domain=:nonnegative),
    _legacy_spec(107, :transitionjump4, :differentiation_state_4_physiological_age, :curve, :differentiation; unit=:physiological_age),
    _legacy_spec(108, :transitionfrequency5, :differentiation_state_5_frequency, :curve, :differentiation; unit=:weight, domain=:nonnegative),
    _legacy_spec(109, :transitionjump5, :differentiation_state_5_physiological_age, :curve, :differentiation; unit=:physiological_age),
    _legacy_spec(20, :rtvitessepr, :dormancy_aging_mode, :curve, :growth; unit=:category, domain=:nonnegative),
    _legacy_spec(21, :rtprolgup, :growth_unit_dormancy_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(22, :rtprolgud, :growth_unit_dormancy_duration, :curve, :growth; unit=:development_time, domain=:nonnegative),
    _legacy_spec(23, :rtproln, :test_dormancy_trial_count, :curve, :growth; unit=:count),
    _legacy_spec(24, :rtprolp, :test_dormancy_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(25, :rtprold, :test_dormancy_lag, :curve, :growth; unit=:development_time, domain=:nonnegative),
    _legacy_spec(26, :rtbasecompt, :topology_counting_base, :curve, :topology; unit=:count),
    _legacy_spec(27, :rttypetop, :topology_counting_unit, :curve, :topology; unit=:category),
    _legacy_spec(29, :rtpbsympodeGu, :sympodial_probability_between_growth_units, :curve, :topology; unit=:probability, domain=:signed_probability),
    _legacy_spec(30, :rtpbsympodeUC, :sympodial_probability_between_growth_cycles, :curve, :topology; unit=:probability, domain=:signed_probability),
    _legacy_spec(32, :rtnben, :maximum_test_count, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(37, :rtpolyini, :initial_polycyclism_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(38, :rtmonocyc, :remaining_monocyclic_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(39, :rtpolycyc, :remaining_polycyclic_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(40, :rt2cyc, :two_cycle_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(41, :rt3cyc, :three_cycle_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(42, :rt4cyc, :four_cycle_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(43, :rtsleepcyc1, :first_cycle_dormancy_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(44, :rtneocyc1, :first_cycle_two_zone_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(45, :rtprefn1, :first_cycle_preformed_test_count, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(46, :rtprefp1, :first_cycle_preformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(47, :rtneod1, :first_cycle_neoformed_test_lag, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(48, :rtneon1, :first_cycle_neoformed_maximum_test_count, :curve, :growth; unit=:count),
    _legacy_spec(49, :rtneop1, :first_cycle_neoformed_test_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(50, :rtneob1, :first_cycle_neoformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(51, :rtneopn1, :first_cycle_secondary_preformed_test_count, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(52, :rtneopp1, :first_cycle_secondary_preformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(111, :rtprefd1, :first_cycle_preformed_distribution_shift, :curve, :growth; unit=:count),
    _legacy_spec(112, :rtneopd1, :first_cycle_neoformed_distribution_shift, :curve, :growth; unit=:count),
    _legacy_spec(53, :rtsleepcyc2, :second_cycle_dormancy_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(54, :rtneocyc2, :second_cycle_two_zone_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(55, :rtprefn2, :second_cycle_preformed_test_count, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(56, :rtprefp2, :second_cycle_preformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(57, :rtneod2, :second_cycle_neoformed_test_lag, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(58, :rtneon2, :second_cycle_neoformed_maximum_test_count, :curve, :growth; unit=:count),
    _legacy_spec(59, :rtneop2, :second_cycle_neoformed_test_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(60, :rtneob2, :second_cycle_neoformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(61, :rtneopn2, :second_cycle_secondary_preformed_test_count, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(62, :rtneopp2, :second_cycle_secondary_preformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(113, :rtprefd2, :second_cycle_preformed_distribution_shift, :curve, :growth; unit=:count),
    _legacy_spec(114, :rtneopd2, :second_cycle_neoformed_distribution_shift, :curve, :growth; unit=:count),
    _legacy_spec(63, :rtsleepcyca, :later_cycle_dormancy_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(64, :rtneocyca, :later_cycle_two_zone_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(65, :rtprefna, :later_cycle_preformed_test_count, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(66, :rtprefpa, :later_cycle_preformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(67, :rtneoda, :later_cycle_neoformed_test_lag, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(68, :rtneona, :later_cycle_neoformed_maximum_test_count, :curve, :growth; unit=:count),
    _legacy_spec(69, :rtneopa, :later_cycle_neoformed_test_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(70, :rtneoba, :later_cycle_neoformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(71, :rtneopna, :later_cycle_secondary_preformed_test_count, :curve, :growth; unit=:count, domain=:nonnegative),
    _legacy_spec(72, :rtneoppa, :later_cycle_secondary_preformed_elongation_probability, :curve, :growth; unit=:probability, domain=:probability),
    _legacy_spec(125, :rtprefda, :later_cycle_preformed_distribution_shift, :curve, :growth; unit=:count),
    _legacy_spec(126, :rtneopda, :later_cycle_neoformed_distribution_shift, :curve, :growth; unit=:count),
    _legacy_spec(73, :rgtypins, :insertion_type, :curve, :geometry; unit=:category),
    _legacy_spec(117, :anginsinit, :initial_organ_insertion_angle, :curve, :geometry; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(118, :deviation, :bearing_axis_deviation_angle, :curve, :geometry; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(74, :rgsympode, :initial_sympodial_angle, :curve, :geometry; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(75, :rgyoung, :young_modulus, :curve, :geometry; unit=:unresolved),
    _legacy_spec(76, :rginflexion, :bending_force_location_ratio, :curve, :geometry; unit=:ratio),
    _legacy_spec(77, :rgconicite, :conicity, :curve, :geometry; unit=:ratio),
    _legacy_spec(78, :rgredres, :straightening_angle, :curve, :geometry; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(79, :rgplagredre, :straightening_zone, :curve, :geometry; unit=:count),
    _legacy_spec(80, :rgflexion, :organ_bending_angle, :curve, :geometry; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(81, :rgaleatoire, :geometric_randomness_ratio, :curve, :geometry; unit=:ratio),
    _legacy_spec(82, :rgsensgeom, :geometry_counting_direction, :curve, :geometry; unit=:direction),
    _legacy_spec(115, :lnginit, :initial_organ_length, :curve, :geometry; unit=:legacy_length, domain=:nonnegative),
    _legacy_spec(83, :reevollng, :length_variation_ratio, :curve, :geometry; unit=:ratio),
    _legacy_spec(84, :renbtestlng, :length_variation_zone, :curve, :geometry; unit=:count),
    _legacy_spec(85, :relaglng, :length_variation_lag, :curve, :geometry; unit=:count),
    _legacy_spec(86, :reevolangins, :insertion_angle_variation_ratio, :curve, :geometry; unit=:ratio),
    _legacy_spec(87, :renbtestangins, :insertion_angle_variation_zone, :curve, :geometry; unit=:count),
    _legacy_spec(88, :relagangins, :insertion_angle_variation_lag, :curve, :geometry; unit=:count),
    _legacy_spec(116, :diaminit, :initial_organ_diameter, :curve, :geometry; unit=:legacy_length, domain=:nonnegative),
    _legacy_spec(89, :reevolgross, :diameter_variation_ratio, :curve, :geometry; unit=:ratio),
    _legacy_spec(90, :renbtestgross, :diameter_variation_zone, :curve, :geometry; unit=:count),
    _legacy_spec(91, :relaggross, :diameter_variation_lag, :curve, :geometry; unit=:count),
    _legacy_spec(92, :reevolsymp, :final_sympodial_angle, :curve, :geometry; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(93, :renbtestsymp, :sympodial_angle_variation_zone, :curve, :geometry; unit=:count),
    _legacy_spec(94, :rgpcntlng, :initial_length_ratio_along_growth_unit, :surface, :geometry; unit=:ratio),
    _legacy_spec(95, :rgpcntgross, :initial_diameter_ratio_along_growth_unit, :surface, :geometry; unit=:ratio),
]

const LEGACY_LATERAL_GLOBAL_SPECS = [
    _legacy_spec(1, :retype, :nature, :curve, :lateral_global; unit=:category),
    _legacy_spec(2, :renbre, :axillary_count, :curve, :lateral_global; unit=:count, domain=:nonnegative),
    _legacy_spec(3, :repbaxil, :axillary_probability, :curve, :lateral_global; unit=:probability, domain=:probability),
    _legacy_spec(4, :redebprod, :production_start, :curve, :lateral_global; unit=:position),
    _legacy_spec(5, :refinprod, :production_end, :curve, :lateral_global; unit=:position),
    _legacy_spec(6, :rgphase, :axillary_phase_angle, :curve, :lateral_global; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(7, :rgphyllotaxie, :phyllotaxy_angle, :curve, :lateral_global; conversion=LEGACY_DEGREE_TO_RADIAN, unit=:radian),
    _legacy_spec(8, :resensbrancret, :delayed_branch_counting_direction, :curve, :lateral_global; unit=:direction),
    _legacy_spec(9, :resensinitret, :delayed_branch_strength_direction, :curve, :lateral_global; unit=:direction),
    _legacy_spec(10, :reDeathInfluence, :bearing_axis_death_influence, :curve, :lateral_global; unit=:category),
]

const LEGACY_ZONE_SPECS = [
    _legacy_spec(1, :rcsautramiret1, :delayed_type_1_minimum_jump, :surface, :branching; unit=:physiological_age),
    _legacy_spec(2, :rcnbvarisautret1, :delayed_type_1_jump_variation_count, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(3, :rcpbvarisautret1, :delayed_type_1_jump_variation_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(4, :rcrythminitret1, :delayed_type_1_initial_rhythm, :surface, :branching; unit=:development_time, domain=:nonnegative),
    _legacy_spec(5, :rcsautramiret2, :delayed_type_2_minimum_jump, :surface, :branching; unit=:physiological_age),
    _legacy_spec(6, :rcnbvarisautret2, :delayed_type_2_jump_variation_count, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(7, :rcpbvarisautret2, :delayed_type_2_jump_variation_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(8, :rcrythminitret2, :delayed_type_2_initial_rhythm, :surface, :branching; unit=:development_time, domain=:nonnegative),
    _legacy_spec(9, :rcpbinitret0, :delayed_initial_state_0_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(10, :rcpbinitret1, :delayed_initial_state_1_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(11, :rcpb_st0, :delayed_state_0_stay_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(14, :rcpb_0_1, :delayed_state_0_to_1_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(15, :rcpb_st1, :delayed_state_1_stay_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(18, :rcpb_1_0, :delayed_state_1_to_0_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(19, :rcpb_st2, :delayed_state_2_stay_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(22, :rcpb_2_0, :delayed_state_2_to_0_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(23, :rcsautramiant, :immediate_minimum_jump, :surface, :branching; unit=:physiological_age),
    _legacy_spec(24, :rcnbvarisautant, :immediate_jump_variation_count, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(25, :rcpbvarisautant, :immediate_jump_variation_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(26, :rcrythminitant, :immediate_initial_rhythm, :surface, :branching; unit=:development_time, domain=:nonnegative),
    _legacy_spec(27, :rcpbinitant, :immediate_initial_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(31, :rcpb_nbant, :immediate_branched_state_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(28, :rcpb_bant, :immediate_unbranched_state_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(34, :rcsautramiretc, :cycle_delayed_minimum_jump, :surface, :branching; unit=:physiological_age),
    _legacy_spec(35, :rcnbvarisautretc, :cycle_delayed_jump_variation_count, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(36, :rcpbvarisautretc, :cycle_delayed_jump_variation_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(37, :rcrythminitretc, :cycle_delayed_initial_rhythm, :surface, :branching; unit=:development_time, domain=:nonnegative),
    _legacy_spec(38, :rcpbinitretcyc, :cycle_delayed_initial_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(42, :rcpb_nbretcyc, :cycle_delayed_branched_state_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(39, :rcpb_bretcyc, :cycle_delayed_unbranched_state_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(45, :rcpbinittrau, :traumatic_initial_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(49, :rcpb_nbtrau, :traumatic_branched_state_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(46, :rcpb_btrau, :traumatic_unbranched_state_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(52, :rcsautramitrau, :traumatic_minimum_jump, :surface, :branching; unit=:physiological_age),
    _legacy_spec(53, :rcnbvarisauttrau, :traumatic_jump_variation_count, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(54, :rcpbvarisauttrau, :traumatic_jump_variation_probability, :surface, :branching; unit=:probability, domain=:probability),
    _legacy_spec(55, :rcrythminittrau, :traumatic_initial_rhythm, :surface, :branching; unit=:development_time, domain=:nonnegative),
    _legacy_spec(12, :rcnb_st0, :delayed_state_0_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(13, :rcd_st0, :delayed_state_0_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(16, :rcnb_st1, :delayed_state_1_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(17, :rcd_st1, :delayed_state_1_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(20, :rcnb_st2, :delayed_state_2_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(21, :rcd_st2, :delayed_state_2_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(29, :rcnb_bant, :immediate_unbranched_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(30, :rcd_bant, :immediate_unbranched_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(32, :rcnb_nbant, :immediate_branched_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(33, :rcd_nbant, :immediate_branched_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(47, :rcnb_btrau, :traumatic_unbranched_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(48, :rcd_btrau, :traumatic_unbranched_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(50, :rcnb_nbtrau, :traumatic_branched_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(51, :rcd_nbtrau, :traumatic_branched_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(40, :rcnb_bretcyc, :cycle_delayed_unbranched_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(41, :rcd_bretcyc, :cycle_delayed_unbranched_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
    _legacy_spec(43, :rcnb_nbretcyc, :cycle_delayed_branched_residence_trial_count, :surface, :branching; unit=:count),
    _legacy_spec(44, :rcd_nbretcyc, :cycle_delayed_branched_minimum_residence, :surface, :branching; unit=:count, domain=:nonnegative),
]

"""
    legacy_parameter_schema()

Return the complete version-2 positional mapping. Lateral indices are templates;
their `index` is the offset within a lateral-production or zone block.
"""
function legacy_parameter_schema()
    rows = NamedTuple[]
    for (scope, specs) in (
        (:initialization, LEGACY_SCALAR_SPECS),
        (:axis, LEGACY_AXIS_SPECS),
        (:lateral_global, LEGACY_LATERAL_GLOBAL_SPECS),
        (:lateral_zone, LEGACY_ZONE_SPECS),
    )
        append!(rows, [(
            scope=scope,
            index=spec.index,
            legacy_name=spec.legacy_name,
            name=spec.name,
            kind=spec.kind,
            group=spec.group,
            conversion=spec.conversion,
            unit=spec.unit,
            domain=spec.domain,
        ) for spec in specs])
    end
    return rows
end
