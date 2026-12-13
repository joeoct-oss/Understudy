//
//  SampleValues.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if DEBUG
    import Foundation

    /// The numbered values the code ``Sample()`` writes gives each value in a list of samples,
    /// so the values differ and stay the same on every run. Only that code calls it, so it is
    /// left out of the docs, and it is written inside `#if DEBUG`, like that code.
    @_documentation(visibility: internal)
    public enum SampleValues {
        /// The UUID whose last hex digits are `number`, such as
        /// `00000000-0000-0000-0000-000000000002` for 2. A number longer than twelve hex digits
        /// fills the digits before them too, and a negative one is taken by its 64-bit pattern,
        /// so every number gets its own UUID.
        public static func uuid(numbered number: Int) -> UUID {
            let bits = UInt64(bitPattern: Int64(number))
            return UUID(
                uuid: (
                    0, 0, 0, 0, 0, 0, 0, 0,
                    byte(of: bits, shiftedBy: 56),
                    byte(of: bits, shiftedBy: 48),
                    byte(of: bits, shiftedBy: 40),
                    byte(of: bits, shiftedBy: 32),
                    byte(of: bits, shiftedBy: 24),
                    byte(of: bits, shiftedBy: 16),
                    byte(of: bits, shiftedBy: 8),
                    byte(of: bits, shiftedBy: 0)
                )
            )
        }

        /// The byte of `bits` that `shift` bits to the right brings to the lowest place.
        private static func byte(of bits: UInt64, shiftedBy shift: UInt64) -> UInt8 {
            UInt8(truncatingIfNeeded: bits >> shift)
        }
    }
#endif
