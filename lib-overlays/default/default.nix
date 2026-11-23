# SPDX-License-Identifier: MIT
{ ... }:
{

  overlay = final: prev: {
    rocn = prev.rocn or { };
  };

}
