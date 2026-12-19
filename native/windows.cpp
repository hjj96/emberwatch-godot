#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <vector>

// Prefer performance cores for the game thread on hybrid Windows CPUs.
// Leave user-defined affinity/CPU sets and all other processes alone.
void prefer_game_cores() {
	HANDLE thread = GetCurrentThread();
	HANDLE process = GetCurrentProcess();
	DWORD_PTR allowed, system;
	if (!GetProcessAffinityMask(process, &allowed, &system) || allowed != system) return;
	ULONG count = 0;
	GetThreadSelectedCpuSets(thread, nullptr, 0, &count);
	if (count) return;
	GetProcessDefaultCpuSets(process, nullptr, 0, &count);
	if (count) return;
	ULONG bytes = 0;
	GetSystemCpuSetInformation(nullptr, 0, &bytes, process, 0);
	if (!bytes) return;
	std::vector<BYTE> buffer(bytes);
	if (!GetSystemCpuSetInformation(reinterpret_cast<PSYSTEM_CPU_SET_INFORMATION>(buffer.data()),
			bytes, &bytes, process, 0)) return;
	std::vector<ULONG> preferred;
	int highest = -1, lowest = 256;
	for (ULONG pos = 0; pos < bytes;) {
		const auto *record = reinterpret_cast<const SYSTEM_CPU_SET_INFORMATION *>(buffer.data() + pos);
		if (!record->Size) return;
		pos += record->Size;
		if (record->Type != CpuSetInformation) continue;
		const auto &cpu = record->CpuSet;
		if (cpu.Group != 0 || (cpu.Allocated && !cpu.AllocatedToTargetProcess)) continue;
		if (cpu.EfficiencyClass < lowest) lowest = cpu.EfficiencyClass;
		if (cpu.EfficiencyClass > highest) {
			preferred.clear();
			highest = cpu.EfficiencyClass;
		}
		if (cpu.EfficiencyClass == highest) preferred.push_back(cpu.Id);
	}
	if (highest > lowest && preferred.size() >= 2)
		SetThreadSelectedCpuSets(thread, preferred.data(), ULONG(preferred.size()));
}
