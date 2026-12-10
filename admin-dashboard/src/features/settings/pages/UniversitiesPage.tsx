import { useEffect, useState } from 'react';
import { api } from '../../../services/api';
import '../../../styles/admin-pages.css';
import { formatDisplayLabel, formatUniversityName } from '../../../utils/display';

type UniversityRow = {
  id: string;
  name: string;
  emailDomains: string[];
  isActive: boolean;
};

export default function UniversitiesPage() {
  const [universities, setUniversities] = useState<UniversityRow[]>([]);
  const [name, setName] = useState('');
  const [domains, setDomains] = useState('');
  const [loading, setLoading] = useState(false);
  const [toast, setToast] = useState<{ type: 'ok' | 'err'; text: string } | null>(null);

  async function loadUniversities() {
    setLoading(true);
    try {
      const res = await api.get('/verification/universities', {
        params: { includeInactive: true },
      });
      setUniversities((res.data.universities as UniversityRow[]) ?? []);
    } catch {
      setToast({ type: 'err', text: 'Unable to load universities.' });
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    loadUniversities();
  }, []);

  async function addUniversity(e: React.FormEvent) {
    e.preventDefault();
    if (!name.trim()) return;
    setLoading(true);
    setToast(null);
    try {
      await api.post('/verification/admin/universities', {
        name: name.trim(),
        emailDomains: domains
          .split(',')
          .map((d) => d.trim().toLowerCase())
          .filter(Boolean),
      });
      setName('');
      setDomains('');
      setToast({ type: 'ok', text: 'University added.' });
      await loadUniversities();
    } catch {
      setToast({ type: 'err', text: 'Could not add university.' });
    } finally {
      setLoading(false);
    }
  }

  async function toggleActive(uni: UniversityRow) {
    setLoading(true);
    try {
      await api.patch(`/verification/admin/universities/${uni.id}`, {
        isActive: !uni.isActive,
      });
      await loadUniversities();
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="adm-page">
      <div className="adm-head">
        <div>
          <span className="adm-pill">Institutions</span>
          <h1>Universities &amp; Domains</h1>
          <p>Manage supported universities and their recognized email domains.</p>
        </div>
      </div>

      <div className="adm-card">
        <form className="adm-form-row" onSubmit={addUniversity}>
          <input
            className="adm-input"
            placeholder="University name"
            value={name}
            onChange={(e) => setName(e.target.value)}
          />
          <input
            className="adm-input"
            placeholder="Domains (comma-separated, e.g. uiz.ac.ma, edu.uiz.ac.ma)"
            value={domains}
            onChange={(e) => setDomains(e.target.value)}
            style={{ minWidth: 280 }}
          />
          <button type="submit" className="adm-btn primary" disabled={loading}>
            + Add University
          </button>
        </form>
      </div>

      {toast && <div className={`adm-toast ${toast.type}`}>{toast.text}</div>}

      <div className="adm-card">
        <div className="adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>University</th>
                <th>Allowed Email Domains</th>
                <th>Status</th>
                <th>Actions</th>
              </tr>
            </thead>
            <tbody>
              {universities.map((u) => (
                <tr key={u.id}>
                  <td><strong>{formatUniversityName(u.name)}</strong></td>
                  <td>{u.emailDomains.join(', ') || '-'}</td>
                  <td>
                    <span className={`adm-badge ${u.isActive ? 'ok' : 'err'}`}>
                      {formatDisplayLabel(u.isActive ? 'ACTIVE' : 'INACTIVE')}
                    </span>
                  </td>
                  <td>
                    <button
                      type="button"
                      className={`adm-btn ${u.isActive ? 'danger' : 'primary'}`}
                      disabled={loading}
                      onClick={() => toggleActive(u)}
                    >
                      {u.isActive ? 'Deactivate' : 'Activate'}
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
