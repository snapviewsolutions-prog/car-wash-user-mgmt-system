import fs from 'fs';
import path from 'path';
import { TreatmentRecommendation } from '@carwash/shared';
import { ScratchAssessmentResult } from './ScratchAssessmentService';

interface RuleRow {
  code: string;
  label: string;
  priority: 'low' | 'medium' | 'high';
  when: Record<string, string | boolean>;
  rationale: string;
}

let cachedRules: RuleRow[] | null = null;

function loadRules(): RuleRow[] {
  if (cachedRules) return cachedRules;
  const file = path.join(__dirname, '../../../config/treatment-rules.yaml');
  const raw = fs.readFileSync(file, 'utf8');
  const rules: RuleRow[] = [];
  const blocks = raw.split(/\n  - code:/).slice(1);
  for (const block of blocks) {
    const code = block.match(/^\s*(\S+)/)?.[1];
    const label = block.match(/label:\s*(.+)/)?.[1]?.trim();
    const priority = block.match(/priority:\s*(\w+)/)?.[1] as RuleRow['priority'];
    const rationale = block.match(/rationale:\s*(.+)/)?.[1]?.trim();
    const scratchSeverity = block.match(/scratchSeverity:\s*(\w+)/)?.[1];
    const interiorClutter = block.includes('interiorClutter: true');
    if (!code || !label || !priority || !rationale) continue;
    const when: Record<string, string | boolean> = {};
    if (scratchSeverity) when.scratchSeverity = scratchSeverity;
    if (interiorClutter) when.interiorClutter = true;
    rules.push({ code, label, priority, when, rationale });
  }
  cachedRules = rules;
  return rules;
}

function mapSeverity(scratch: ScratchAssessmentResult): string {
  if (scratch.severity === 'severe') return 'severe';
  if (scratch.severity === 'moderate') return 'moderate';
  if (scratch.severity === 'mild') return 'mild';
  return 'none';
}

/** P6.6 — rules v1 compiled from YAML. */
export class TreatmentRecommendationEngine {
  recommend(
    scratch: ScratchAssessmentResult,
    opts?: { interiorClutter?: boolean },
  ): TreatmentRecommendation[] {
    const rules = loadRules();
    const scratchSeverity = mapSeverity(scratch);
    const out: TreatmentRecommendation[] = [];

    for (const rule of rules) {
      const when = rule.when;
      if (when.scratchSeverity && when.scratchSeverity !== scratchSeverity) continue;
      if (when.interiorClutter === true && !opts?.interiorClutter) continue;
      out.push({
        code: rule.code,
        label: rule.label,
        priority: rule.priority,
        rationale: rule.rationale,
      });
    }

    return out.length ? out : [
      {
        code: 'STANDARD_WASH',
        label: 'Standard wash package',
        priority: 'low',
        rationale: 'No rule match — default service package.',
      },
    ];
  }
}

export const treatmentRecommendationEngineInstance = new TreatmentRecommendationEngine();
