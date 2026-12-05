import test from 'node:test';
import assert from 'node:assert/strict';
import {mins,duration,fmt,late,hourly,monthBounds,validDate,validTime,today} from '../src/calculator.js';
test('duration and time validation',()=>{assert.equal(mins('09:30:00'),570);assert.equal(duration('18:30','20:00'),90);assert.equal(duration('20:00','18:30'),0);assert.equal(fmt(90),'1h 30m');assert.equal(validTime('23:59'),true);assert.equal(validTime('24:00'),false)});
test('late arrival and absent days',()=>{assert.equal(late({status:'present',check_in:'09:45',shift_start:'09:30'}),15);assert.equal(late({status:'absent'}),0);assert.equal(late({status:'present',check_in:'09:20',shift_start:'09:30'}),0)});
test('pay estimate and month boundaries',()=>{assert.equal(hourly({working_days:26,paid_hours:8},{monthly_salary:20800,multiplier:1.5}),150);assert.deepEqual(monthBounds('2026-12'),['2026-12-01','2027-01-01']);assert.deepEqual(monthBounds('2027-02'),['2027-02-01','2027-03-01']);assert.equal(validDate('2026-02-30'),false);assert.equal(validDate('2024-02-29'),true);assert.match(today(),/^\d{4}-\d{2}-\d{2}$/)});
