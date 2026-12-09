--
-- SPDX-License-Identifier: BSD-2-Clause
--
-- Copyright (c) 2026 Peter Rugg
-- All rights reserved.
--
-- Redistribution and use in source and binary forms, with or without
-- modification, are permitted provided that the following conditions
-- are met:
-- 1. Redistributions of source code must retain the above copyright
--    notice, this list of conditions and the following disclaimer.
-- 2. Redistributions in binary form must reproduce the above copyright
--    notice, this list of conditions and the following disclaimer in the
--    documentation and/or other materials provided with the distribution.
--
-- THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
-- ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
-- IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
-- ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
-- FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
-- DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
-- OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
-- HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
-- LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
-- OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
-- SUCH DAMAGE.
--

{-|
    Module      : RISCV.RV32_Zicbom
    Description : RISC-V RV32 Base cache management operations

    The 'RISCV.RV32_Zicbom' module provides the description of the RISC-V
    Cache-Management Operations
-}

module RISCV.RV32_Zicbom (
-- * RV32 Zicbom, instruction definitions
  cbo_inval
, cbo_clean
, cbo_flush
, rv32_cbom
-- * Extract and shrink functions
, rv32_zicbom_disass
, rv32_zicbom_extract
, rv32_zicbom_shrink
) where

import RISCV.Helpers (pretty_cbo, ExtractedRegs)
import InstrCodec (DecodeBranch, (-->), encode, Instruction)
import Prelude hiding (and, or)

cbo_inval_raw =                      "000000000000 rs1[4:0] 010 00000 0001111"
cbo_inval rs1 = encode cbo_inval_raw        rs1
cbo_clean_raw =                      "000000000001 rs1[4:0] 010 00000 0001111"
cbo_clean rs1 = encode cbo_clean_raw        rs1
cbo_flush_raw =                      "000000000010 rs1[4:0] 010 00000 0001111"
cbo_flush rs1 = encode cbo_flush_raw        rs1

rv32_zicbom_disass :: [DecodeBranch String]
rv32_zicbom_disass = [ cbo_inval_raw --> pretty_cbo "cbo.inval"
                     , cbo_clean_raw --> pretty_cbo "cbo.clean"
                     , cbo_flush_raw --> pretty_cbo "cbo.flush" ]

extract_cbo :: String -> Integer -> ExtractedRegs
extract_cbo instr rs1 = (False, Nothing, Just rs1, Nothing, \x y z -> encode instr y)

rv32_zicbom_extract :: [DecodeBranch ExtractedRegs]
rv32_zicbom_extract = [ cbo_inval_raw --> extract_cbo cbo_inval_raw
                      , cbo_clean_raw --> extract_cbo cbo_clean_raw
                      , cbo_flush_raw --> extract_cbo cbo_flush_raw
                      ]

shrink_cbo :: Integer -> [Instruction]
shrink_cbo rs1 = []

rv32_zicbom_shrink :: [DecodeBranch [Instruction]]
rv32_zicbom_shrink = [ cbo_inval_raw --> shrink_cbo
                     , cbo_clean_raw --> shrink_cbo
                     , cbo_flush_raw --> shrink_cbo ]

-- | List of RVZiCBOM instructions
rv32_cbom :: Integer -> [Instruction]
rv32_cbom rs1 = [ cbo_inval rs1
                , cbo_clean rs1
                , cbo_flush rs1 ]
