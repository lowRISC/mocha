# CVA6-CHERI design verification document

CVA6-CHERI's primary testbench uses [TestRIG][testrig-repo].
This is described in an IEEE Design and Test [paper][testrig-cite].
The methodology allows for directed-random tandem verification against the Sail golden model.
Implementations are augmented with RVFI (RISC-V Formal Interface) and DII (Direct Instruction Injection).
RVFI allows per-instruction comparison, reducing the risk of divergent behaviour being missed.
DII allows counterexample shrinking, dramatically accelerating failure diagnosis, and authoring directed random templates without constraints on control flow.

## Goals
* **DV**
  * Verify all CPU instructions perform according to the RISC-V specification.
  * Define error scenarios and compare against Sail.

## Testbench architecture

### Golden model
The Sail model functions as the golden model for how the DUT should behave.
The Capabilities Limited [sail-riscv][capltd-sail-riscv] model has the required ISA version and extensions to compare against CVA6-CHERI.

### Stimulus strategy
The granularity for describing directed random tests is the Template, which can specify instruction distributions and structured sequences of instructions.
The current templates are maintained in [QuickCheckVEngine][ctsrd-qcvengine].
The following are example templates that target different areas of behaviour for the non-CHERI aspects of the core:
 - `mem`: tests memory interactions, biasing towards loads and stores to the same address.
 - `control`: tests branches and jumps. Note that although RVFI-DII does not divert control flow as a result of a jump, the architectural address is still reported by RVFI, so is covered.
 - `cache`: biases towards instructions that will cause cache refills and other cache behaviours.
 - `muldiv`: tests RISC-V 'M' extension.
 - `pte`: tests page table interactions.
 - `random`: tests a structured mix of all base instructions, including sub-templates designed to mirror common software patterns.

 The following focus on CHERI behaviours:
 - `capinspect`: tests instructions to extract capability fields;
 - `caparith`: tests instructions that manipulate capabilities.
 - `capcontrol`: tests instructions that use CHERI instructions to divert control flow.
 - `capmisc`: tests instructions that are not covered by other means, such as building new capabilities.
 - `capcache`: tests memory instructions and caches with CHERI instructions, for example ensuring capability tags are preserved when expected.
 - `capdecode`: Tests introspection on the encoded capability format.
 - `caprandom`: Tests a structured mix of all CHERI and base instructions, including sub-templates designed to mirror common software patterns.

These templates will be extended and more templates added as needed to meet required coverage closure.

### Functional coverage

Functional coverage is collected from the RVFI trace by UVM covergroups in the TestRIG environment.
The V1 covergroup covers every RV64I base instruction.
The following covergroups are planned for V2:
 - An instruction covergroup for each enabled extension: M, A, F, D, C, Zcb, B, Zicsr and Zifencei.
 - CHERI instructions, crossed with the tag, sealed state, permissions and bounds of their capability operands.
 - Exceptions and interrupts, by cause and privilege mode, including each CHERI exception cause.
 - Microarchitectural events, such as cache refills and evictions, TLB misses, branch mispredictions and pipeline stalls ([#601][uarch-cov-issue]).

## Limitations
The RVFI-DII interface bypasses the instruction cache of the core.
It is instead covered by the `icache` testpoint of the [testplan][cva6-cheri-testplan].
Architectural non-determinism is a problem for tandem verification approaches as spurious divergences occur when the model and DUT make different decisions.
One example is WARL CSRs: in this case we change the model to match the DUT.
Another is store conditional, where success or failure may depend on the state of the DUT's cache.
This can be addressed by restricting store conditionals to being run in more constrained tests.

[testrig-repo]: https://github.com/capabilities-limited/testrig
[testrig-cite]: https://doi.org/10.1109/MDAT.2023.3262741
[capltd-sail-riscv]: https://github.com/Capabilities-Limited/cheri-alliance-sail-riscv/tree/testrig-cva6
[ctsrd-qcvengine]: https://github.com/CTSRD-CHERI/QuickCheckVEngine/tree/0.9.8.2-upgrade
[uarch-cov-issue]: https://github.com/lowRISC/mocha/issues/601
[cva6-cheri-testplan]: ../../hw/ip/cva6_cheri/data/cva6_cheri_testplan.hjson
