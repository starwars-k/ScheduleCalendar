document.addEventListener('DOMContentLoaded', () => {
    console.log('Owner App Inquiry Viewer initialized.');
    
    // Future integration point for fetching inquiries from ScheduleCalendar backend API
    const resolveButtons = document.querySelectorAll('.btn-resolve');
    resolveButtons.forEach(btn => {
        btn.addEventListener('click', (e) => {
            const card = e.target.closest('.inquiry-card');
            const badge = card.querySelector('.badge');
            badge.textContent = 'Resolved';
            badge.className = 'badge status-resolved';
            badge.style.backgroundColor = '#e3f2fd';
            badge.style.color = '#1565c0';
            e.target.textContent = 'Closed';
            e.target.disabled = true;
            e.target.style.backgroundColor = '#86868b';
        });
    });
});

    // Version DropDownButton interaction and merge data mapping
    const versionDropdown = document.getElementById('version-dropdown');
    if (versionDropdown) {
        versionDropdown.addEventListener('change', (e) => {
            const selectedVersion = e.target.value;
            console.log(`Switched view to version/merge: ${selectedVersion}`);
            // Sample hookable data structure for version details
            const versionDetails = {
                'v45': { title: 'PR #45 - User Data Isolation', desc: 'Hardened user data isolation and ownership checks.' },
                'v42': { title: 'PR #42 - Custom Weekday Recurrence', desc: 'Added custom weekday recurrence and 24-hour Calendar Day timeline.' },
                'v40': { title: 'PR #40 - Shift Salary & Payroll', desc: 'Added per-shift salary for unlinked jobs and payroll controls.' },
                'v34': { title: 'PR #34 - Issue-First Workflow', desc: 'Synced README/UI flows and added Issue-First workflow documentation.' },
                'v20': { title: 'PR #20 - Payroll Circle Dashboard', desc: 'Added circular Payroll dashboard with period and take-home controls.' }
            };
            const details = versionDetails[selectedVersion];
            if (details) {
                console.log(`Loaded details for ${details.title}: ${details.desc}`);
            }
        });
    }

    // Inquiry Auto-Edit Condition Controls & Check Mark Validation Logic
    const saveConditionsBtn = document.getElementById('save-conditions-btn');
    const saveFeedback = document.getElementById('save-feedback');
    
    if (saveConditionsBtn && saveFeedback) {
        saveConditionsBtn.addEventListener('click', () => {
            const targetCategory = document.getElementById('target-category').value;
            const minChars = document.getElementById('min-chars').value;
            const exclusionKeywords = document.getElementById('exclusion-keywords').value;

            // Validation check
            if (!minChars || parseInt(minChars) < 1) {
                alert('Please enter a valid minimum character length.');
                return;
            }

            console.log('Saving Auto-Edit Conditions:', {
                targetCategory,
                minChars: parseInt(minChars),
                exclusionKeywords: exclusionKeywords.split(',').map(k => k.trim())
            });

            // Show visual feedback
            saveFeedback.classList.remove('hidden');
            saveConditionsBtn.style.backgroundColor = '#28a745';
            
            setTimeout(() => {
                saveFeedback.classList.add('hidden');
                saveConditionsBtn.style.backgroundColor = '#34c759';
            }, 2500);
        });
    }
