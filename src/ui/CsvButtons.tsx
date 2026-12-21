import React, { useState } from 'react';
import { View } from 'react-native';
import { exportHistory, pickHistory } from '../app/csvFiles';
import { Box } from '../core/box';
import { settleImport } from '../core/dayCheck';
import { useEnv } from './ctx';
import { Confirm, ListRow, toast, Txt } from './kit';

/** Export and import rows; import validates the whole file, confirms, then replaces all history. */
export function CsvRows() {
  const env = useEnv();
  const { t } = env;
  const [pending, setPending] = useState<{ boxes: Box[]; menstrual: Set<string> } | null>(null);
  const doExport = () => exportHistory(env).catch(() => toast(t('exportFailed')));
  const doImport = async () => {
    const p = await pickHistory(env);
    if (p === undefined) return;
    if (p === null) return toast(t('importInvalid'));
    setPending(p);
  };
  const answer = async (yes: boolean) => {
    const p = pending!;
    setPending(null);
    if (!yes) return;
    try {
      await env.repo.replaceAll(p.boxes, p.menstrual);
    } catch {
      return toast(t('importInvalid')); // rolled back; old history is intact
    }
    // The file is in; a failed settle only leaves some imported days open until they are edited.
    await env.wrote(settleImport([env.prayer], env.repo, env.settings)).catch(() => {});
    toast(t('importDone'));
    await env.run();
  };
  return (
    <>
      <ListRow icon="download" title={t('exportHistory')} onPress={doExport} />
      <ListRow icon="upload" title={t('importHistory')} onPress={doImport} />
      <Confirm
        open={!!pending}
        title={t('importConfirmTitle')}
        body={
          <View style={{ gap: 12 }}>
            <Txt v="bodyMedium" muted>{t('importConfirmBody')}</Txt>
            <Txt v="bodyMedium" muted>{t('importRecords', { count: pending?.boxes.length ?? 0 })}</Txt>
            <Txt v="bodyMedium" muted>{t('importGapNote')}</Txt>
          </View>
        }
        ok={t('importReplace')}
        cancel={t('cancel')}
        danger
        onAnswer={answer}
      />
    </>
  );
}
