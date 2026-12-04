/**
 * Unit tests for class-validator integration
 */
import 'reflect-metadata';

import { ArrayMaxSize, ArrayMinSize } from 'class-validator';
import { describe, expect, it } from 'vitest';

import { inferClassValidatorProperties } from './class-validator-integration';
import { ToolProp } from './decorators';

describe('class-validator integration', () => {
  it('infers array constraints when class-validator decorators are used', () => {
    class TestDto {
      @ArrayMinSize(1)
      @ArrayMaxSize(5)
      @ToolProp({ items: { type: 'string' } })
      tags: string[];
    }

    const inferred = inferClassValidatorProperties(TestDto.prototype, 'tags');

    expect(inferred.minItems).toBe(1);
    expect(inferred.maxItems).toBe(5);
    expect(inferred.isArray).toBe(true);
  });
});
