# Tutorial parameter provenance

`tutorial_branching.fpa` is an authored synthetic parameter file derived from
the repository's `synthetic_delayed_stage1` fixture. It retains that fixture's
deterministic two-internode, delayed-branching event sequence and seed.

Three geometry-only records were changed to make the coupling output readable
at metre scale after the explicit centimetre-to-metre scene conversion:

- initial organ insertion angle: `0` to `35` degrees;
- initial organ length: `0.1` to `20` centimetres;
- initial organ diameter: `0.01` to `1` centimetre.

The file is algorithmic and uncalibrated. It is included under the repository
MIT license and must not be described as a measured or calibrated species.
