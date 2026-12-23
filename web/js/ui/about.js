// About box: what ACE is, credits, the data in the loaded sources and how to cite it.

// Standard references for the data sources used by the original ACE datasets,
// keyed by the last part of the dataset name (field.level.SOURCE).
const DATA_REFS = {
  NCEP: 'NCEP/NCAR Reanalysis: Kalnay, E., et al., 1996: The NCEP/NCAR 40-Year Reanalysis Project. Bull. Amer. Meteor. Soc., 77, 437–471.',
  CMAP: 'CMAP precipitation: Xie, P., and P. A. Arkin, 1997: Global precipitation: A 17-year monthly analysis based on gauge observations, satellite estimates, and numerical model outputs. Bull. Amer. Meteor. Soc., 78, 2539–2558.',
  IMERG: 'IMERG precipitation (1998–2024 daily climatology made for ACE): Huffman, G. J., et al., 2023: GPM IMERG Final Precipitation L3 1 day 0.1 degree x 0.1 degree V07. Goddard Earth Sciences Data and Information Services Center (GES DISC), https://doi.org/10.5067/GPM/IMERGDF/DAY/07.',
  IMERG05: 'IMERG precipitation (1998–2024 daily climatology made for ACE): Huffman, G. J., et al., 2023: GPM IMERG Final Precipitation L3 1 day 0.1 degree x 0.1 degree V07. Goddard Earth Sciences Data and Information Services Center (GES DISC), https://doi.org/10.5067/GPM/IMERGDF/DAY/07.',
  IMERG05Am: 'IMERG precipitation (1998–2024 daily climatology made for ACE): Huffman, G. J., et al., 2023: GPM IMERG Final Precipitation L3 1 day 0.1 degree x 0.1 degree V07. Goddard Earth Sciences Data and Information Services Center (GES DISC), https://doi.org/10.5067/GPM/IMERGDF/DAY/07.',
  NOAA: 'NOAA interpolated OLR: Liebmann, B., and C. A. Smith, 1996: Description of a complete (interpolated) outgoing longwave radiation dataset. Bull. Amer. Meteor. Soc., 77, 1275–1277.',
};

const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

export function initAbout(lib) {
  const dlg = document.getElementById('dlg-about');
  document.getElementById('btn-about').addEventListener('click', () => {
    document.getElementById('about-body').innerHTML = aboutHTML(lib);
    dlg.showModal();
  });
}

function aboutHTML(lib) {
  const bySource = new Map();          // data source suffix -> dataset names
  for (const name of lib.names()) {
    const suffix = name.split('.').slice(2).join('.');
    if (!bySource.has(suffix)) bySource.set(suffix, []);
    bySource.get(suffix).push(name);
  }
  const dataItems = [...bySource.entries()].map(([suffix, names]) => {
    const ref = DATA_REFS[suffix];
    return `<li><b>${esc(suffix)}</b> (${names.length} dataset${names.length > 1 ? 's' : ''})${ref ? `: ${esc(ref.split(': ').slice(1).join(': '))}` : ': see the dataset’s source file for its citation.'}</li>`;
  }).join('');
  const sources = lib.sources.map((s) => `<li>${esc(s.name)}: ${s.ok ? `${s.datasets.length} datasets` : 'not reachable'} <span class="muted">(${esc(s.url)})</span></li>`).join('');
  return `
    <p>ACE explores the long-term average annual cycle of weather and climate fields, day by day and place by place.
      It separates the smooth seasonal curve (annual and semiannual harmonics) from the sharper features inside the
      year (the <i>HF</i>, high-frequency, component), and uses a wavelet analysis to find and map them: monsoon onsets,
      midsummer droughts, jet-stream jumps. In the words of its 2005 manuscript, the harmonics are the seasons'
      <i>strides</i>; ACE looks for the <i>steps</i> and <i>stumbles</i>. Its significance index is a screening aid:
      features it flags deserve a sceptical second look.</p>
    <h4>History and credits</h4>
    <ul>
      <li>Original ACE (IDL), 2000–2006: created by Brian Mapes, University of Miami; widget version by Nik Buenning;
        interface work by Douglas G. Dirks (2006). ACE 2.0 was distributed on DVD in 2006 and 2011.</li>
      <li>The ideas behind ACE, its significance index and its onset maps are described in Mapes, B. E., N. Buenning,
        and co-authors, 2005: <i>Strides, steps and stumbles in the march of the seasons.</i> Unpublished manuscript
        (submitted to Bull. Amer. Meteor. Soc., 2004; revised 2005). The <i>Start here</i> sessions reproduce several of
        its figures.</li>
      <li>The original work was supported by the NOAA Office of Global Programs (Pan-American Climate Studies and the
        Climate Prediction Program for the Americas) and by the National Science Foundation (grants ATM-0112715 and
        ATM-0097116).</li>
      <li>Wavelet routines after Torrence, C., and G. P. Compo, 1998: A practical guide to wavelet analysis.
        Bull. Amer. Meteor. Soc., 79, 61–78.</li>
      <li>This web version reproduces the IDL analysis (checked against the original per-cell surveys) and runs in any
        modern browser with no installation. Coastlines: Natural Earth (public domain).</li>
    </ul>
    <h4>Data in this view</h4>
    <ul>${dataItems || '<li>No datasets loaded.</li>'}</ul>
    <h4>Sources</h4>
    <ul>${sources}</ul>
    <h4>How to cite</h4>
    <p>For ACE itself, cite Mapes et al. (2005, above) and this site. Please also cite the datasets you use (above). A citable archive of the ACE data library, with a DOI, is planned;
      until then, give this site’s address and the date you used it. A link to any view (<i>Copy link</i>) records exactly
      what you looked at.</p>`;
}
